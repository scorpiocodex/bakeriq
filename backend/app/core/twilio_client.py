"""Twilio integration — client + signature verification.

We use Twilio for the WhatsApp Business Platform (Sandbox in dev, real
sender in prod).

Signature verification protects the inbound webhook: Twilio signs every
request with HMAC-SHA1 of (URL + sorted-form-data) using your Auth Token.
We verify the signature on every request and reject anything that doesn't
match — without this, anyone could POST to our webhook and fake messages.

The FastAPI dependency returns verified form fields to the webhook handler.
"""

from collections.abc import AsyncGenerator
from contextlib import aclosing

from fastapi import HTTPException, Request, status
from python_multipart.multipart import parse_options_header
from starlette.formparsers import FormParser, MultiPartException
from twilio.request_validator import RequestValidator
from twilio.rest import Client

from app.core.config import settings


# WhatsApp media arrive as URLs. Allow room for encoded text and metadata.
TWILIO_MAX_BODY_BYTES = 64 * 1024

_twilio_client: Client | None = None


def get_twilio_client() -> Client:
    """Return the singleton twilio REST client"""
    global _twilio_client
    if _twilio_client is None:
        _twilio_client = Client(settings.TWILIO_ACCOUNT_SID, settings.TWILIO_AUTH_TOKEN)
    return _twilio_client


async def _bounded_body(request: Request) -> AsyncGenerator[bytes, None]:
    size = 0
    async with aclosing(request.stream()) as stream:
        async for chunk in stream:
            size += len(chunk)
            if size > TWILIO_MAX_BODY_BYTES:
                raise HTTPException(status_code=413, detail="Twilio webhook body too large")
            yield chunk


async def verify_twilio_signature(request: Request) -> dict[str, str]:
    """Parse a bounded form and return its fields only after authentication."""
    signature = request.headers.get("X-Twilio-Signature")
    if not signature:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Missing X-Twilio-Signature header",
        )

    content_type, _ = parse_options_header(request.headers.get("Content-Type"))
    if content_type != b"application/x-www-form-urlencoded":
        raise HTTPException(status_code=415, detail="Expected a URL-encoded Twilio form")

    content_length = request.headers.get("Content-Length")
    if content_length is not None:
        try:
            declared_size = int(content_length)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail="Invalid Content-Length") from exc
        if declared_size > TWILIO_MAX_BODY_BYTES:
            raise HTTPException(status_code=413, detail="Twilio webhook body too large")

    # Reconstruct Twilio URL
    url = f"{settings.PUBLIC_BASE_URL.rstrip('/')}{request.url.path}"
    if request.url.query:
        url = f"{url}?{request.url.query}"

    # Use only the URL-encoded parser and keep its existing form semantics.
    try:
        async with aclosing(_bounded_body(request)) as stream:
            form = await FormParser(request.headers, stream).parse()
    except MultiPartException as exc:
        raise HTTPException(status_code=400, detail=exc.message) from exc
    params = {key: value for key, value in form.items() if isinstance(value, str)}

    validator = RequestValidator(settings.TWILIO_AUTH_TOKEN)
    if not validator.validate(url, params, signature):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Invalid Twilio Signature",
        )
    return params
