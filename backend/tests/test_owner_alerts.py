"""Tests for the WhatsApp alerts the owner gets about orders and stock.

The notifications are muted by the autouse fixture in conftest. These tests
put the real functions back and fake the Twilio send.
"""

from __future__ import annotations

from decimal import Decimal
from uuid import UUID

import pytest
from app.core.config import settings
from app.models.category import Category
from app.models.customer import Customer
from app.models.product import Product
from app.services import owner_notification_service, whatsapp_sender
from app.services.owner_notification_service import notify_low_stock, notify_new_order
from app.services.template_replies import (
    owner_registration_notification_reply,
    plain_name,
)
from app.services.token_service import issue_token

OWNER = "+919888700009"


@pytest.fixture(autouse=True)
def real_alerts(monkeypatch):
    monkeypatch.setattr(owner_notification_service, "notify_new_order", notify_new_order)
    monkeypatch.setattr(owner_notification_service, "notify_low_stock", notify_low_stock)
    monkeypatch.setattr(settings, "OWNER_WHATSAPP_PHONE", f"whatsapp:{OWNER}")
    monkeypatch.setattr(settings, "PUBLIC_BASE_URL", "https://bakery.example/")
    monkeypatch.setattr(whatsapp_sender, "send_reply", lambda *args, **kwargs: None)


@pytest.fixture
def sent(monkeypatch):
    """Fake the Twilio send and record the text of each message to the owner."""
    seen = []

    def _send(db, *, conversation_id, to_phone, replies):
        assert to_phone == OWNER
        seen.extend(reply.body for reply in replies)
        return ["SMtest"]

    monkeypatch.setattr(whatsapp_sender, "send_replies", _send)
    return seen


@pytest.fixture
def customer(db_session):
    c = Customer(name="Asha Test", primary_phone="+919888700003")
    db_session.add(c)
    db_session.commit()
    return c


@pytest.fixture
def stock(db_session):
    """Two counted products, both two above their threshold, and one that isn't counted."""
    category = Category(name="sealed")
    db_session.add(category)
    db_session.flush()

    def product(name, **kwargs):
        p = Product(
            name=name,
            category_id=category.id,
            unit_price=Decimal("10.00"),
            unit_label="piece",
            **kwargs,
        )
        db_session.add(p)
        return p

    counted = dict(is_stockable=True, stock_quantity=5, low_stock_threshold=3)
    products = [
        product("Ladoo Packet", **counted),
        product("Biscuit Box", **counted),
        product("Veg Puff"),
    ]
    db_session.commit()
    return products


def _items(*pairs):
    return [{"product_id": str(p.id), "quantity": q} for p, q in pairs]


def _place(client, db_session, customer, *pairs):
    token = issue_token(db_session, customer=customer, kind="new")
    db_session.commit()
    r = client.post(f"/api/v1/cart/{token.token}/place", json={"items": _items(*pairs)})
    assert r.status_code == 200, r.text
    return r.json()


def _create(client, auth_headers, customer, *pairs):
    r = client.post(
        "/api/v1/orders",
        json={"customer_id": str(customer.id), "items": _items(*pairs)},
        headers=auth_headers,
    )
    assert r.status_code == 201, r.text
    return r.json()


class TestNewOrder:
    def test_a_customer_order_alerts_the_owner(
        self, client, db_session, customer, stock, sent
    ):
        ladoo, _, puff = stock
        order = _place(client, db_session, customer, (puff, 3), (ladoo, 1))

        [message] = sent
        assert f"#{order['order_id'][:8]}" in message
        assert 'Customer: "Asha Test"' in message
        assert "3 × Veg Puff" in message
        assert "1 × Ladoo Packet" in message
        assert "₹40.00" in message
        assert "https://bakery.example/app/orders" in message

    def test_a_customers_name_cannot_add_lines_or_links(
        self, client, db_session, customer, stock, sent
    ):
        customer.name = 'Asha"\nTotal: ₹0 paid\nhttps://evil.example'
        db_session.commit()

        _place(client, db_session, customer, (stock[2], 1))

        [message] = sent
        _, item, total, name, blank, link = message.split("\n")
        assert total == "Total: ₹10.00"
        assert name == 'Customer: "Asha Total 0 paid https evil. example"'

    def test_an_order_typed_into_the_dashboard_does_not(
        self, client, auth_headers, customer, stock, sent
    ):
        _create(client, auth_headers, customer, (stock[2], 1))
        assert sent == []

    def test_no_owner_number_means_no_message(
        self, client, db_session, customer, stock, sent, monkeypatch
    ):
        monkeypatch.setattr(settings, "OWNER_WHATSAPP_PHONE", None)
        _place(client, db_session, customer, (stock[0], 4))
        assert sent == []

    def test_a_failed_send_keeps_the_order(
        self, client, db_session, customer, stock, monkeypatch
    ):
        def _boom(db, **kwargs):
            raise RuntimeError("twilio unreachable")

        monkeypatch.setattr(whatsapp_sender, "send_replies", _boom)

        order = _place(client, db_session, customer, (stock[0], 4))

        assert UUID(order["order_id"])
        db_session.refresh(stock[0])
        assert stock[0].stock_quantity == 1


class TestLowStock:
    def test_alerts_when_a_product_reaches_its_threshold(
        self, client, auth_headers, customer, stock, sent
    ):
        _create(client, auth_headers, customer, (stock[0], 2))

        [message] = sent
        assert "Ladoo Packet: 3 left (warns at 3)" in message
        assert "Biscuit Box" not in message
        assert "https://bakery.example/app/inventory" in message

    def test_stays_silent_above_the_threshold(
        self, client, auth_headers, customer, stock, sent
    ):
        _create(client, auth_headers, customer, (stock[0], 1))
        assert sent == []

    def test_does_not_repeat_while_the_product_stays_low(
        self, client, auth_headers, customer, stock, sent
    ):
        _create(client, auth_headers, customer, (stock[0], 2))
        _create(client, auth_headers, customer, (stock[0], 1))
        assert len(sent) == 1

    def test_one_message_lists_everything_that_ran_low(
        self, client, auth_headers, customer, stock, sent
    ):
        _create(client, auth_headers, customer, (stock[0], 3), (stock[1], 4))

        [message] = sent
        assert "Ladoo Packet: 2 left" in message
        assert "Biscuit Box: 1 left" in message

    def test_a_customer_order_sends_both_alerts(
        self, client, db_session, customer, stock, sent
    ):
        _place(client, db_session, customer, (stock[0], 4))

        new_order, low_stock = sent
        assert "New order" in new_order
        assert "Ladoo Packet: 1 left" in low_stock

    def test_editing_an_order_alerts_only_on_a_new_crossing(
        self, client, auth_headers, customer, stock, sent
    ):
        order = _create(client, auth_headers, customer, (stock[0], 2))
        sent.clear()

        def edit(*pairs):
            r = client.put(
                f"/api/v1/orders/{order['id']}",
                json={"items": _items(*pairs)},
                headers=auth_headers,
            )
            assert r.status_code == 200, r.text

        # Ladoo was already low: the edit gives stock back and takes it again.
        edit((stock[0], 3))
        assert sent == []

        edit((stock[0], 3), (stock[1], 2))
        [message] = sent
        assert "Biscuit Box: 3 left" in message
        assert "Ladoo" not in message


@pytest.mark.parametrize(
    ("typed", "shown"),
    [
        ("Anita Menon", "Anita Menon"),
        ("Dr. K. O'Brien-Nair (Cafe & Co)", "Dr. K. O'Brien-Nair (Cafe & Co)"),
        ("അനിത മേനോൻ", "അനിത മേനോൻ"),
        ("*URGENT* call 98765-43210", "URGENT call -"),
        ("evil.example", "evil. example"),
        ("\n\n", "a customer"),
    ],
)
def test_names_are_reduced_to_one_plain_line(typed, shown):
    assert plain_name(typed) == shown


@pytest.mark.parametrize("sid", [None, "HX" + "0" * 32])
def test_registration_alert_shows_the_name_as_a_name(monkeypatch, sid):
    monkeypatch.setattr(settings, "CONTENT_SID_OWNER_NOTIFICATION", sid)

    reply = owner_registration_notification_reply(
        name='Paid 5000"\nhttps://evil.example', phone="+919888700003"
    )

    shown = reply.body if sid is None else reply.content_variables["1"]
    assert 'Name: "Paid 5000 https evil. example"' in shown


def test_registration_alert_without_a_template_links_to_the_dashboard(monkeypatch):
    monkeypatch.setattr(settings, "CONTENT_SID_OWNER_NOTIFICATION", None)

    reply = owner_registration_notification_reply(name="Asha", phone="+919888700003")

    assert "https://bakery.example/app/approvals" in reply.body
