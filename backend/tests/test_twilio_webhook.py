import anyio
import pytest
from starlette.datastructures import Headers
from twilio.request_validator import RequestValidator

from app.api.v1 import webhooks
from app.core.config import settings
from app.main import app
from app.services.reply import Reply

WEBHOOK_PATH = "/api/v1/webhooks/twilio"
FORM_TYPE = "application/x-www-form-urlencoded"


def _stream_status(headers, *chunks):
    """Call the app with separate ASGI chunks; an extra read fails the test."""
    sent = []
    messages = iter(chunks)

    async def receive():
        return {"type": "http.request", "body": next(messages), "more_body": True}

    async def send(message):
        sent.append(message)

    scope = {
        "type": "http",
        "method": "POST",
        "scheme": "http",
        "path": WEBHOOK_PATH,
        "query_string": b"",
        "headers": Headers(headers).raw,
    }
    anyio.run(app, scope, receive, send)
    return sent[0]["status"]


@pytest.mark.parametrize(
    ("headers", "expected"),
    [
        ({"Content-Type": FORM_TYPE}, 403),
        (
            {
                "Content-Type": "multipart/form-data; boundary=test",
                "X-Twilio-Signature": "invalid",
            },
            415,
        ),
        (
            {
                "Content-Type": FORM_TYPE,
                "Content-Length": "65537",
                "X-Twilio-Signature": "invalid",
            },
            413,
        ),
    ],
)
def test_webhook_rejects_headers_before_reading_body(headers, expected):
    assert _stream_status(headers) == expected


@pytest.mark.parametrize("declared_size", [None, "65536"])
def test_webhook_caps_cumulative_body_even_without_accurate_length(declared_size):
    headers = {"Content-Type": FORM_TYPE, "X-Twilio-Signature": "invalid"}
    if declared_size is not None:
        headers["Content-Length"] = declared_size
    assert (
        _stream_status(
            headers, b"Body=" + b"a" * (32 * 1024 - 5), b"b" * (32 * 1024), b"c"
        )
        == 413
    )


def test_webhook_authenticates_form_and_dispatches_verified_fields(client, monkeypatch):
    monkeypatch.setattr(settings, "PUBLIC_BASE_URL", "https://bakery.example/")
    monkeypatch.setattr(settings, "TWILIO_AUTH_TOKEN", "test-token")
    calls = []

    def dispatch(db, phone, body, customer, pending):
        calls.append((phone, body))
        return [Reply.text("Received")]

    monkeypatch.setattr(webhooks, "_dispatch", dispatch)
    path = f"{WEBHOOK_PATH}?source=whatsapp"
    form = {
        "From": "whatsapp:+15550100123",
        "Body": "  café + tea  ",
        "MessageSid": "SM" + "1" * 32,
    }
    signature = RequestValidator("test-token").compute_signature(
        f"https://bakery.example{path}", form
    )
    headers = {"Content-Type": f"{FORM_TYPE}; charset=UTF-8"}
    rejected = client.post(
        path, data=form, headers={**headers, "X-Twilio-Signature": "invalid"}
    )
    assert rejected.status_code == 403
    assert calls == []

    accepted = client.post(
        path, data=form, headers={**headers, "X-Twilio-Signature": signature}
    )
    assert accepted.status_code == 200
    assert "<Message>Received</Message>" in accepted.text
    assert calls == [("+15550100123", "café + tea")]
