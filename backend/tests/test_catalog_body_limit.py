"""Request body limits for catalog writes."""

import asyncio

import pytest
from app.main import app

LIMIT = 64 * 1024
ITEM_ID = "00000000-0000-0000-0000-000000000001"


@pytest.mark.parametrize("resource", ["products", "categories"])
@pytest.mark.parametrize("method", ["POST", "PUT"])
@pytest.mark.parametrize("with_content_length", [True, False])
def test_catalog_rejects_oversized_body(resource, method, with_content_length):
    path = f"/api/v1/{resource}"
    if method == "PUT":
        path += f"/{ITEM_ID}"
    headers = [(b"content-type", b"application/json")]
    chunks = iter([b"{}" + b" " * (LIMIT - 2), b" "])
    if with_content_length:
        headers.append((b"content-length", str(LIMIT + 1).encode()))
    scope = {
        "type": "http",
        "method": method,
        "path": path,
        "query_string": b"",
        "headers": headers,
    }
    reads = 0
    statuses = []

    async def receive():
        nonlocal reads
        reads += 1
        # Deliver real ASGI chunks; test clients can coalesce a body iterator.
        return {"type": "http.request", "body": next(chunks), "more_body": reads == 1}

    async def send(message):
        if message["type"] == "http.response.start":
            statuses.append(message["status"])

    asyncio.run(app(scope, receive, send))

    assert statuses == [413]
    assert reads == (0 if with_content_length else 2)


def test_catalog_accepts_body_at_limit(client, auth_headers):
    body = b'{"name":"pastry"}'.ljust(LIMIT, b" ")
    response = client.post(
        "/api/v1/categories",
        content=body,
        headers={**auth_headers, "Content-Type": "application/json"},
    )

    assert response.status_code == 201
    assert response.json()["name"] == "pastry"
