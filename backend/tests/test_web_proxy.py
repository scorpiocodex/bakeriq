"""The dev reverse proxy that puts /web and /app behind the api's one public URL."""

import asyncio

import httpx2
import pytest
from app.api.v1 import web_proxy
from app.main import app
from fastapi.testclient import TestClient

_REAL_ASYNC_CLIENT = httpx2.AsyncClient


@pytest.fixture
def upstream(monkeypatch):
    """Replace the proxy's outbound client with one that answers from a handler and
    records what it was asked, so no dev server needs to be running."""
    seen: list[httpx2.Request] = []
    reply = {"status": 200, "headers": {}, "content": b"<html>upstream</html>"}

    def handler(request: httpx2.Request) -> httpx2.Response:
        seen.append(request)
        return httpx2.Response(reply["status"], headers=reply["headers"], content=reply["content"])

    def factory(*args, **kwargs):
        return _REAL_ASYNC_CLIENT(*args, transport=httpx2.MockTransport(handler), **kwargs)

    monkeypatch.setattr(web_proxy.httpx2, "AsyncClient", factory)
    return type("Upstream", (), {"seen": seen, "reply": reply})


@pytest.fixture
def proxy():
    return TestClient(app)


def test_web_goes_to_the_customer_app_with_path_and_query_intact(proxy, upstream):
    r = proxy.get("/web/new/abc123?x=1&y=two")
    assert r.status_code == 200
    assert r.text == "<html>upstream</html>"
    assert str(upstream.seen[0].url) == "http://frontend-customer:5174/web/new/abc123?x=1&y=two"


def test_app_goes_to_the_dashboard(proxy, upstream):
    proxy.get("/app/approvals")
    assert str(upstream.seen[0].url) == "http://frontend:5173/app/approvals"


@pytest.mark.parametrize("path", ["/web", "/web/", "/app", "/app/"])
def test_bare_and_trailing_slash_routes_are_proxied_too(proxy, upstream, path):
    assert proxy.get(path).status_code == 200
    assert len(upstream.seen) == 1


def test_method_and_body_are_forwarded(proxy, upstream):
    proxy.post("/web/anything", content=b"payload-bytes", headers={"Content-Type": "text/plain"})
    request = upstream.seen[0]
    assert request.method == "POST"
    assert request.content == b"payload-bytes"


@pytest.mark.parametrize("path", ["/web", "/web/", "/web/x", "/app", "/app/", "/app/x"])
def test_oversized_content_length_is_rejected(upstream, monkeypatch, path):
    monkeypatch.setattr(web_proxy, "MAX_PROXY_BODY_BYTES", 4)

    async def receive():
        pytest.fail("The proxy read the body despite its oversized Content-Length")

    assert _stream_status(path, receive, headers=[(b"content-length", b"5")]) == 413
    assert not upstream.seen


def _stream_status(path, receive, *, headers=None):
    # TestClient reads request content into a single ASGI message.
    # Supply receive events directly to exercise the actual streaming boundary.
    messages = []
    if headers is None:
        headers = [(b"transfer-encoding", b"chunked")]

    async def send(message):
        messages.append(message)

    scope = {
        "type": "http",
        "method": "POST",
        "path": path,
        "query_string": b"",
        "headers": headers,
    }
    asyncio.run(app(scope, receive, send))
    return messages[0]["status"]


@pytest.mark.parametrize(("last_chunk", "status"), [(b"34", 200), (b"345", 413)])
def test_body_limit_counts_chunks_without_content_length(
    monkeypatch, upstream, last_chunk, status
):
    monkeypatch.setattr(web_proxy, "MAX_PROXY_BODY_BYTES", 4)
    chunks = iter([b"12", last_chunk])

    async def receive():
        chunk = next(chunks)
        return {"type": "http.request", "body": chunk, "more_body": chunk == b"12"}

    assert _stream_status("/web/x", receive) == status
    if status == 200:
        assert upstream.seen[0].content == b"1234"
    else:
        assert not upstream.seen


def test_incomplete_body_times_out(monkeypatch, upstream):
    monkeypatch.setattr(web_proxy, "PROXY_BODY_TIMEOUT_SECONDS", 0.01)
    chunks = iter([b"12"])

    async def receive():
        chunk = next(chunks, None)
        if chunk is None:
            # Bound the test itself in case the proxy has no deadline.
            await asyncio.sleep(0.1)
            return {"type": "http.request", "body": b"", "more_body": False}
        return {"type": "http.request", "body": chunk, "more_body": True}

    assert _stream_status("/app/x", receive) == 408
    assert not upstream.seen


def test_the_incoming_host_header_is_not_forwarded(proxy, upstream):
    """The upstream dev server is addressed by its own name; passing the caller's Host through
    would break Vite's allowedHosts check."""
    proxy.get("/web/x")
    assert upstream.seen[0].headers["host"] == "frontend-customer:5174"


def test_upstream_status_and_headers_come_back_without_hop_by_hop_ones(proxy, upstream):
    upstream.reply.update(status=404, headers={"x-from-vite": "yes", "connection": "keep-alive"}, content=b"nope")
    r = proxy.get("/web/missing")
    assert r.status_code == 404
    assert r.text == "nope"
    assert r.headers["x-from-vite"] == "yes"
    assert "keep-alive" not in r.headers.get("connection", "")


def test_redirects_are_returned_to_the_caller_not_followed(proxy, upstream):
    upstream.reply.update(status=302, headers={"location": "/web/login"}, content=b"")
    r = proxy.get("/web/old", follow_redirects=False)
    assert r.status_code == 302
    assert r.headers["location"] == "/web/login"
    assert len(upstream.seen) == 1
