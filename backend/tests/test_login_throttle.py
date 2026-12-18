"""Password guessing limit on POST /api/v1/auth/login, and the password byte cap."""

import pytest
from app.schemas.user import UserCreate
from app.services import login_throttle
from pydantic import ValidationError
from redis.exceptions import ConnectionError as RedisConnectionError

PASSWORD = "test-password-1234"


def _login(client, password, email="test@bakeriq.com", forwarded=None):
    headers = {"X-Forwarded-For": forwarded} if forwarded else {}
    return client.post(
        "/api/v1/auth/login",
        data={"username": email, "password": password},
        headers=headers,
    )


def _use_up(client, **kwargs):
    for _ in range(login_throttle.MAX_ATTEMPTS):
        assert _login(client, "wrong-password", **kwargs).status_code == 401


def test_blocks_after_the_limit_even_with_the_right_password(client, test_user):
    _use_up(client)
    response = _login(client, PASSWORD)
    assert response.status_code == 429
    assert 0 < int(response.headers["Retry-After"]) <= login_throttle.WINDOW_SECONDS


def test_right_password_clears_the_count(client, test_user):
    for _ in range(login_throttle.MAX_ATTEMPTS - 1):
        _login(client, "wrong-password")
    assert _login(client, PASSWORD).status_code == 200
    _use_up(client)


def test_unknown_email_is_counted_the_same_way(client):
    _use_up(client, email="nobody@bakeriq.com")
    assert _login(client, "x", email="nobody@bakeriq.com").status_code == 429


def test_one_address_cannot_lock_out_another(client, test_user):
    _use_up(client, forwarded="203.0.113.5")
    assert _login(client, PASSWORD, forwarded="203.0.113.5").status_code == 429
    assert _login(client, PASSWORD, forwarded="198.51.100.7").status_code == 200


def test_only_the_last_forwarded_address_counts(client, test_user):
    # The caller writes the earlier entries; the proxy appends the last one.
    for attempt in range(login_throttle.MAX_ATTEMPTS):
        _login(client, "wrong-password", forwarded=f"10.0.0.{attempt}, 203.0.113.5")
    response = _login(client, PASSWORD, forwarded="10.9.9.9, 203.0.113.5")
    assert response.status_code == 429


def test_ipv6_addresses_in_one_block_share_a_count(client, test_user):
    for attempt in range(login_throttle.MAX_ATTEMPTS):
        _login(client, "wrong-password", forwarded=f"2001:db8:1:2::{attempt + 1}")
    assert _login(client, PASSWORD, forwarded="2001:db8:1:2:ffff::9").status_code == 429
    assert _login(client, PASSWORD, forwarded="2001:db8:1:3::1").status_code == 200


def test_login_still_works_when_redis_is_down(client, test_user, monkeypatch):
    def unavailable():
        raise RedisConnectionError("simulated outage")

    monkeypatch.setattr(login_throttle, "get_redis", unavailable)
    assert _login(client, PASSWORD).status_code == 200


def test_password_is_capped_at_72_bytes():
    assert UserCreate(email="a@bakeriq.com", password="x" * 72)
    assert UserCreate(email="a@bakeriq.com", password="é" * 36)
    with pytest.raises(ValidationError, match="72 bytes"):
        UserCreate(email="a@bakeriq.com", password="é" * 37)
