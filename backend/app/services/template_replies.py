"""Content Template Reply factories shared by handlers and tasks.

These factories wrap CONTENT_SID_* template references in Reply objects,
with graceful text fallbacks when the SID isn't bootstrapped yet (fresh
checkout that hasn't run scripts/bootstrap_content_templates.py). Both
the fast-path customer_handler and the LLM safety-valve task in
tasks/llm.py import from here so the rendered UX matches across both
paths — when the team lead taps "New order" via the greeting card vs.
when an LLM-parsed message produces a cart-link card, they're literally
the same Twilio Content Template rendering.
"""

from __future__ import annotations

import re
import unicodedata

from app.core.config import settings
from app.services.reply import Reply


def cart_link_reply(token: str, link: str) -> Reply:
    """Cart-link Content Template Reply.

    The customer sees a card with body "Tap to review and confirm your
    order:" and an Open cart button that navigates to the issued link.
    Falls back to a plain-text URL message if CONTENT_SID_CART_LINK
    isn't set.

    Args:
        token: The web session token (last path segment of `link`).
            Substituted into the template's URL via {{1}}.
        link: The full cart link, used as both the audit-log body and
            the fallback message body.
    """
    sid = settings.CONTENT_SID_CART_LINK
    if sid is None:
        return Reply.text(
            f"Tap here to open your cart:\n\n{link}\n\n"
            "_The link expires in 30 minutes._"
        )
    return Reply.template(
        sid,
        variables={"1": token},
        log_body=f"Tap to review and confirm your order: {link}",
    )


def nav_reply() -> Reply:
    """Mid-conversation nav Reply — Reorder/New/Status buttons.

    Used after a substantive bot reply (menu listing, order status,
    LLM no-match apology, etc.) to offer the customer their next
    action. Falls back to a text prompt if CONTENT_SID_NAV isn't set.
    """
    sid = settings.CONTENT_SID_NAV
    if sid is None:
        return Reply.text("Reply *menu*, *new order*, or *order status* to continue.")
    return Reply.template(
        sid,
        log_body="What would you like to do next? "
        "[Reorder last / New order / Order status]",
    )


def fallback_reply() -> Reply:
    """Fallback Reply — Menu/New/Status buttons.

    Used when the bot received input it understood as an order intent
    but couldn't match any item to today's menu. Includes a Menu button
    (unlike nav_reply which only offers Reorder/New/Status) because
    customers in this branch typically need to see what IS available
    rather than reorder.

    Falls back to a text prompt if CONTENT_SID_FALLBACK isn't set.
    """
    sid = settings.CONTENT_SID_FALLBACK
    if sid is None:
        return Reply.text("Reply *menu*, *new order*, or *order status* to continue.")
    return Reply.template(
        sid,
        log_body="Sorry, I couldn't process that. [Menu / New order / Order status]",
    )


def order_confirmation_reply(
    short_id: str,
    items_summary: str,
    total: str,
) -> Reply:
    """Post-order-placement Reply — order confirmation with buttons.

    Sent from cart.py after a customer confirms & places an order
    via the web app. Preserves the same information as the old
    free-text confirmation (order id, itemized list, total,
    status-update note) but adds tappable [Order status] [Menu]
    [New order] buttons matching the rest of the bot UX.

    items_summary: one line per item, newline-separated.
        e.g. "• 2 × Veg Puff — ₹36\\n• 1 × Ladoo — ₹15"

    Twilio has a practical ~1024-char cap per template variable.
    Very large orders (say, 20+ line items) could theoretically
    exceed that; we truncate defensively with a "... and N more"
    tail rather than failing the send.
    """
    sid = settings.CONTENT_SID_ORDER_CONFIRMATION

    # Defensive truncation. 1024 - overhead for other variables
    # and body text — 800 gives comfortable headroom.
    MAX_ITEMS_CHARS = 800
    if len(items_summary) > MAX_ITEMS_CHARS:
        # Find the last newline before the limit so we truncate
        # on a whole-line boundary, not mid-item.
        cutoff = items_summary.rfind("\n", 0, MAX_ITEMS_CHARS)
        if cutoff == -1:
            cutoff = MAX_ITEMS_CHARS
        truncated_lines = items_summary[:cutoff].count("\n") + 1
        total_lines = items_summary.count("\n") + 1
        hidden = total_lines - truncated_lines
        items_summary = items_summary[:cutoff] + f"\n... and {hidden} more items"

    if sid is None:
        # Fallback to free-text form matching pre-template UX.
        body = (
            f"Order #{short_id} confirmed!\n\n"
            f"{items_summary}\n\n"
            f"Total: {total}\n\n"
            f"We'll send updates as your order progresses."
        )
        return Reply.text(body)

    return Reply.template(
        sid,
        variables={
            "1": short_id,
            "2": items_summary,
            "3": total,
        },
        log_body=(
            f"Order #{short_id} confirmed!\n\n"
            f"{items_summary}\n\n"
            f"Total: {total}\n\n"
            f"We'll send updates as your order progresses."
        ),
    )


def registration_link_reply(token: str, link: str) -> Reply:
    """Registration webform link — sent when an unknown phone messages the bot.

    Body: "Welcome to BakeriQ! Tap the button to register."
    CTA:  Register now → link

    Fallback if CONTENT_SID_REGISTRATION_LINK is unset (bootstrap not run):
    plain text with the URL inline.
    """
    sid = settings.CONTENT_SID_REGISTRATION_LINK
    if sid is None:
        return Reply.text(
            "Welcome to BakeriQ!\n\n"
            "Tap this link to register:\n\n"
            f"{link}\n\n"
            "_The link expires in 12 hours._"
        )
    return Reply.template(
        sid,
        variables={"1": token},
        log_body=f"Welcome to BakeriQ! Register now: {link}",
    )


def plain_name(name: str, limit: int = 60) -> str:
    """Make a name someone else typed safe to put in a message to the owner.

    Customers choose their own name, so it could carry extra lines or a link.
    This keeps one line of letters (any script), digits and the punctuation
    names use, with nothing WhatsApp would make tappable. It cannot judge the
    words, so show the result where it reads as a name.
    """
    text = "".join(
        ch
        if unicodedata.category(ch)[0] in "LMN" or ch in "'’&(),.-\u200c\u200d"
        else " "
        for ch in name
    )
    if sum(ch.isdigit() for ch in text) > 6:  # a phone or account number
        text = "".join(" " if ch.isdigit() else ch for ch in text)
    text = re.sub(r"\.(?=\S)", ". ", text)  # "example.com" would become a link
    return " ".join(text.split())[:limit] or "a customer"


def owner_registration_notification_reply(name: str, phone: str) -> Reply:
    """Owner-facing notification card when a new pending registration lands.

    Sent to OWNER_WHATSAPP_PHONE from owner_notification_service.
    Body: 'New registration:\\n{{1}} — {{2}}\\n\\nTap to review on the dashboard.'
    Buttons: [Open dashboard] → dashboard URL
    """
    # Labelled and quoted, so a name cannot read as the alert's own words. Done in
    # the value itself, so the template on Twilio needs no change.
    name = f'Name: "{plain_name(name, limit=40)}"'
    sid = settings.CONTENT_SID_OWNER_NOTIFICATION
    dashboard_url = settings.PUBLIC_BASE_URL.rstrip("/") + "/app/approvals"
    if sid is None:
        # Text fallback if template not bootstrapped
        return Reply.text(
            f"New registration:\n{name} — {phone}\n\nReview at: {dashboard_url}"
        )
    return Reply.template(
        sid,
        variables={"1": name, "2": phone},
        log_body=(f"New registration: {name} — {phone}. Review at {dashboard_url}."),
    )


def invoice_link_reply(token: str, link: str) -> Reply:
    """
    CTA card linking to the customer's latest invoice.
    Sent when the customer taps Invoice on the order-confirmation card.
    The token is minted at that moment rather than baked into the
    confirmation, so it's fresh whenever they ask.
    """
    sid = settings.CONTENT_SID_INVOICE_LINK
    if sid is None:
        return Reply.text(
            f"Here's your latest invoice:\n\n{link}\n\n_The link works for 24 hours._"
        )
    return Reply.template(
        sid,
        variables={"1": token},
        log_body=f"Here's your latest invoice: {link}",
    )


def approved_reply(name: str) -> Reply:
    """Welcome card for a newly approved customer.

    Buttons are New order and Menu only — not the usual three. A customer
    approved thirty seconds ago has no order history, so Reorder last and
    Order status would both dead-end. The nav card offers all three later,
    once those actions mean something.
    """
    first_name = name.split()[0] if name else "there"
    sid = settings.CONTENT_SID_APPROVED
    if sid is None:
        return Reply.text(
            f"Good news {first_name} — you're approved!\n\n"
            "You can start ordering now. Reply *new order* to begin, "
            "or *menu* to see what's available today."
        )
    return Reply.template(
        sid,
        variables={"1": first_name},
        log_body=(
            f"Good news {first_name} — you're approved! You can start ordering now."
        ),
    )
