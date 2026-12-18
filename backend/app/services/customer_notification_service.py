"""Customer notification service — outbound alerts to customers.

Two triggers. The owner approving a registration: the webform tells the
customer "you'll get a WhatsApp message once the bakery owner approves
you", and the bot's awaiting-approval reply says "I'll let you know as
soon as you're approved". And an order moving on: the order confirmation
says "We'll send updates as your order progresses".

Mirrors owner_notification_service in shape and fail semantics: sync,
best-effort, never raises. The approval or status change is already
committed by the time we get here, so a Twilio failure must not undo it.
The customer finds out either way the next time they message the bot.

The order messages are free-form text, which WhatsApp only delivers within
24 hours of the customer's last message. A bakery taking orders further
ahead than that would need approved message templates.

Rejection deliberately doesn't notify. Neither the form nor the bot
promised a message in that case, and an unprompted "you've been turned
down" is a worse experience than the polite decline the bot already
gives if they message again.
"""

from __future__ import annotations

import logging

from sqlalchemy.orm import Session

from app.models.customer import Customer, PreferredPhone
from app.models.order import Order, OrderStatus
from app.services import conversation_log, whatsapp_sender
from app.services.reply import Reply
from app.services.template_replies import approved_reply

logger = logging.getLogger(__name__)


def _status_message(order: Order, first_name: str) -> str | None:
    number = f"#{str(order.id)[:8]}"
    if order.status == OrderStatus.preparing:
        return (
            f"👩‍🍳 Hi {first_name}, we've started preparing your order {number}.\n\n"
            "We'll message you when it's ready."
        )
    if order.status == OrderStatus.ready:
        return (
            f"📦 Good news {first_name} — your order {number} is ready!\n\n"
            f"Total: ₹{float(order.total_amount):.2f}\n"
            "Out for delivery very soon. Reply *invoice* for your bill."
        )
    if order.status == OrderStatus.delivering:
        return f"🛵 Hi {first_name}, your order {number} is on its way!"
    if order.status == OrderStatus.cancelled:
        return (
            f"Hi {first_name}, your order {number} has been cancelled.\n\n"
            "Reply *new order* to place another."
        )
    return None


def notify_order_status(db: Session, order: Order) -> None:
    """Tell the customer where their order now stands.

    Called from the order status endpoint after a change worth reporting is
    committed. Skips drafts, inactive customers and customers not on
    WhatsApp. Never raises — see the module docstring.
    """
    order_id = order.id
    try:
        customer = order.customer
        if order.is_draft or not customer.is_active or not customer.whatsapp_enabled:
            return

        first_name = customer.name.split()[0] if customer.name else "there"
        body = _status_message(order, first_name)
        if body is None:
            return

        phone = customer.primary_phone
        if (
            customer.preferred_channel_phone == PreferredPhone.SECONDARY
            and customer.secondary_phone
        ):
            phone = customer.secondary_phone

        conversation = conversation_log.get_or_create_conversation(
            db,
            phone=phone,
            customer_id=customer.id,
        )

        sids = whatsapp_sender.send_replies(
            db,
            conversation_id=conversation.id,
            to_phone=phone,
            replies=[Reply.text(body)],
        )

        if any(sid is None for sid in sids):
            logger.warning(
                "notify_order_status: send returned None SID for order=%s", order_id
            )
        else:
            logger.info("notify_order_status: sent for order=%s", order_id)

        db.commit()
    except Exception as e:
        # Broad except: the status change is already committed and must stand.
        logger.exception(
            "notify_order_status: exception sending for order %s: %s",
            order_id,
            e,
        )
        db.rollback()


def notify_approved(db: Session, customer: Customer) -> None:
    """Tell a newly approved customer they can start ordering.

    Called from the approvals endpoint after the Customer row is
    committed. Never raises — see the module docstring.
    """
    try:
        conversation = conversation_log.get_or_create_conversation(
            db,
            phone=customer.primary_phone,
            customer_id=customer.id,
        )

        reply = approved_reply(customer.name)

        sids = whatsapp_sender.send_replies(
            db,
            conversation_id=conversation.id,
            to_phone=customer.primary_phone,
            replies=[reply],
        )

        if any(sid is None for sid in sids):
            logger.warning(
                "notify_approved: send returned None SID for customer=%s — "
                "they may not have received the welcome",
                customer.id,
            )
        else:
            logger.info(
                "notify_approved: sent to %s (customer=%s)",
                customer.primary_phone,
                customer.id,
            )

        db.commit()
    except Exception as e:
        # Broad except: the approval is already committed and must stand.
        logger.exception(
            "notify_approved: exception sending to customer %s: %s",
            customer.id,
            e,
        )
        db.rollback()
