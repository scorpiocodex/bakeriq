"""Tests for the "your order is ready" WhatsApp message.

The notification is muted by the autouse fixture in conftest. These tests
either spy on it (to see when the endpoint calls it) or put the real
function back with the Twilio send faked (to see what it would send).
"""

from __future__ import annotations

from uuid import UUID

import pytest
from app.models.category import Category
from app.models.customer import Customer, PreferredPhone
from app.models.order import Order, OrderStatus
from app.models.product import Product
from app.services import customer_notification_service, whatsapp_sender

# Bound at import, before the conftest mute replaces the module attribute.
from app.services.customer_notification_service import notify_order_ready

PRIMARY = "+919888700001"
SECONDARY = "+919888700002"


@pytest.fixture
def order(client, db_session, auth_headers) -> Order:
    """A received order for a WhatsApp customer, placed through the API."""
    customer = Customer(
        name="Meera Nair", primary_phone=PRIMARY, whatsapp_enabled=True
    )
    category = Category(name="savoury")
    db_session.add_all([customer, category])
    db_session.commit()
    product = Product(
        name="Veg Puff", category_id=category.id, unit_price=18, unit_label="piece"
    )
    db_session.add(product)
    db_session.commit()

    r = client.post(
        "/api/v1/orders",
        json={
            "customer_id": str(customer.id),
            "items": [{"product_id": str(product.id), "quantity": 2}],
        },
        headers=auth_headers,
    )
    assert r.status_code == 201, r.text
    return db_session.get(Order, UUID(r.json()["id"]))


@pytest.fixture
def calls(monkeypatch):
    """Record the orders the endpoint asks to be notified about."""
    seen = []
    monkeypatch.setattr(
        customer_notification_service,
        "notify_order_ready",
        lambda db, order: seen.append(order.id),
    )
    return seen


@pytest.fixture
def sent(monkeypatch):
    """Fake the Twilio send and record (phone, replies)."""
    seen = []

    def _send(db, *, conversation_id, to_phone, replies):
        seen.append((to_phone, replies))
        return ["SMtest"]

    monkeypatch.setattr(whatsapp_sender, "send_replies", _send)
    return seen


def _move(client, auth_headers, order, status: str):
    r = client.patch(
        f"/api/v1/orders/{order.id}/status",
        json={"status": status},
        headers=auth_headers,
    )
    assert r.status_code == 200, r.text
    return r


class TestWhenTheEndpointNotifies:
    def test_marking_ready_notifies_once(self, client, auth_headers, order, calls):
        _move(client, auth_headers, order, "preparing")
        _move(client, auth_headers, order, "ready")
        assert calls == [order.id]

    def test_skipping_straight_to_ready_notifies(
        self, client, auth_headers, order, calls
    ):
        _move(client, auth_headers, order, "ready")
        assert calls == [order.id]

    def test_repeating_ready_stays_silent(self, client, auth_headers, order, calls):
        _move(client, auth_headers, order, "ready")
        _move(client, auth_headers, order, "ready")
        assert calls == [order.id]

    @pytest.mark.parametrize("status", ["preparing", "delivering", "cancelled"])
    def test_other_statuses_stay_silent(
        self, client, auth_headers, order, calls, status
    ):
        _move(client, auth_headers, order, status)
        assert calls == []


class TestTheMessage:
    def test_names_the_order_and_total(self, db_session, order, sent):
        notify_order_ready(db_session, order)

        [(phone, [reply])] = sent
        assert phone == PRIMARY
        assert f"#{str(order.id)[:8]} is ready" in reply.body
        assert "Meera" in reply.body
        assert "₹36.00" in reply.body

    def test_uses_the_preferred_second_phone(self, db_session, order, sent):
        order.customer.secondary_phone = SECONDARY
        order.customer.preferred_channel_phone = PreferredPhone.SECONDARY
        db_session.commit()

        notify_order_ready(db_session, order)

        assert [phone for phone, _ in sent] == [SECONDARY]

    @pytest.mark.parametrize("field", ["whatsapp_enabled", "is_active"])
    def test_skips_customers_who_cannot_be_messaged(
        self, db_session, order, sent, field
    ):
        setattr(order.customer, field, False)
        db_session.commit()

        notify_order_ready(db_session, order)

        assert sent == []

    def test_skips_drafts(self, db_session, order, sent):
        order.is_draft = True
        db_session.commit()

        notify_order_ready(db_session, order)

        assert sent == []

    def test_a_failed_send_keeps_the_status_change(
        self, client, db_session, auth_headers, order, monkeypatch
    ):
        def _boom(db, **kwargs):
            raise RuntimeError("twilio unreachable")

        monkeypatch.setattr(whatsapp_sender, "send_replies", _boom)
        monkeypatch.setattr(
            customer_notification_service, "notify_order_ready", notify_order_ready
        )

        r = _move(client, auth_headers, order, "ready")

        assert r.json()["status"] == "ready"
        db_session.refresh(order)
        assert order.status == OrderStatus.ready
