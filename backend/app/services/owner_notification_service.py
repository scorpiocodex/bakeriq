"""Owner notification service — sends a WhatsApp card to the bakery owner
when something needs their attention.

Three triggers: a new pending registration from the webform, an order a
customer places in the web app, and a product running low on stock. What
caused the alert succeeds whether or not the message lands; failures are
logged and swallowed, and the dashboard still shows everything.

The order and stock alerts are free-form text, which WhatsApp only delivers
within 24 hours of the owner's last message to the bakery's number. Outside
that, an approved message template would be needed.

Owner phone is configured via OWNER_WHATSAPP_PHONE in .env. If unset,
notification is a no-op (with a warning log). Useful for local dev
without a real owner phone.
"""

from __future__ import annotations

import logging
from uuid import UUID

from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.order import Order
from app.services import conversation_log, inventory_service, whatsapp_sender
from app.services.reply import Reply
from app.services.template_replies import (
    owner_registration_notification_reply,
    plain_name,
)

logger = logging.getLogger(__name__)


def notify_new_registration(db: Session, *, name: str, phone: str) -> None:
    """Send the owner a WhatsApp card announcing a new registration.

    Called from the /register/{token} POST endpoint after PendingRegistration
    is created and the token consumed.

    Fail semantics: never raises. Twilio errors, missing config, etc.
    all log-and-continue. The registration itself is already committed
    before we reach here; the notification is a nice-to-have.
    """
    owner_phone = settings.OWNER_WHATSAPP_PHONE
    if not owner_phone:
        logger.warning(
            "notify_new_registration: OWNER_WHATSAPP_PHONE not set — "
            "notification skipped (name=%r phone=%r)",
            name,
            phone,
        )
        return

    # Normalise the owner phone the same way the webhook does — strip
    # the 'whatsapp:' prefix if present so the conversation_log call
    # sees a plain phone number.
    owner_phone_plain = owner_phone.replace("whatsapp:", "").strip()

    try:
        # Use the owner's own conversation for audit logging. The owner
        # may not have a Customer row (they're a User, not a Customer),
        # so we get_or_create by phone only, without customer_id.
        conversation = conversation_log.get_or_create_conversation(
            db,
            phone=owner_phone_plain,
            customer_id=None,
        )

        reply = owner_registration_notification_reply(name=name, phone=phone)

        sids = whatsapp_sender.send_replies(
            db,
            conversation_id=conversation.id,
            to_phone=owner_phone_plain,
            replies=[reply],
        )

        if any(sid is None for sid in sids):
            logger.warning(
                "notify_new_registration: send returned None SID "
                "(name=%r phone=%r) — owner may not receive card",
                name,
                phone,
            )
        else:
            logger.info(
                "notify_new_registration: sent to owner %s "
                "(new: name=%r phone=%r) sids=%s",
                owner_phone_plain,
                name,
                phone,
                sids,
            )

        db.commit()
    except Exception as e:
        # Broad except: any failure here must not fail the caller.
        # We already committed the registration; the customer got their
        # success response. Notification is best-effort.
        logger.exception("notify_new_registration: exception sending to owner: %s", e)
        db.rollback()


def notify_new_order(db: Session, order: Order) -> None:
    """Tell the owner a customer has placed an order.

    Called after a web-app order is committed. Orders the owner types into
    the dashboard don't alert. Never raises.
    """
    order_id = order.id
    try:
        lines = "\n".join(
            f"• {item.quantity} × {item.product_name}" for item in order.items
        )
        # The name is the only text the customer chose. It goes last, labelled and
        # quoted, so it cannot pass for the total or a note about payment.
        _send_to_owner(
            db,
            f"🛒 New order #{str(order_id)[:8]}\n"
            f"{lines}\n"
            f"Total: ₹{float(order.total_amount):.2f}\n"
            f'Customer: "{plain_name(order.customer.name, limit=40)}"\n\n'
            f"{_dashboard('orders')}",
        )
    except Exception:
        logger.exception("notify_new_order: failed for order %s", order_id)
        db.rollback()


def notify_low_stock(db: Session, *, already_low: set[UUID]) -> None:
    """Tell the owner which products have just run low.

    `already_low` is inventory_service.low_stock_ids() from before the change,
    so a product alerts when it crosses its threshold and not on every order
    after that. Never raises.
    """
    try:
        newly_low = [
            product
            for product in inventory_service.list_stock(db, low_only=True)
            if product.id not in already_low
        ]
        if not newly_low:
            return
        lines = "\n".join(
            f"• {p.name}: {p.stock_quantity} left (warns at {p.low_stock_threshold})"
            for p in newly_low
        )
        _send_to_owner(db, f"⚠️ Low stock\n{lines}\n\n{_dashboard('inventory')}")
    except Exception:
        logger.exception("notify_low_stock: failed")
        db.rollback()


def _dashboard(page: str) -> str:
    return f"{settings.PUBLIC_BASE_URL.rstrip('/')}/app/{page}"


def _send_to_owner(db: Session, body: str) -> None:
    owner_phone = settings.OWNER_WHATSAPP_PHONE
    if not owner_phone:
        logger.warning("Owner alert skipped: OWNER_WHATSAPP_PHONE not set")
        return
    owner_phone = owner_phone.replace("whatsapp:", "").strip()

    conversation = conversation_log.get_or_create_conversation(
        db, phone=owner_phone, customer_id=None
    )
    sids = whatsapp_sender.send_replies(
        db,
        conversation_id=conversation.id,
        to_phone=owner_phone,
        replies=[Reply.text(body)],
    )
    if any(sid is None for sid in sids):
        logger.warning("Owner alert: send returned None SID")
    db.commit()
