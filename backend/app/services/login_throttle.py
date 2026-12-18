"""Slow down password guessing on the dashboard login.

Attempts are counted in Redis per client address and email. Keying on both
means someone guessing from elsewhere cannot lock the owner out. A correct
password clears the count. If Redis is unreachable the login goes ahead: a
cache outage should not lock the owner out of their own dashboard.
"""

import hashlib
import ipaddress
import logging

from fastapi import Request
from redis.exceptions import RedisError

from app.core.redis_client import get_redis

logger = logging.getLogger(__name__)

MAX_ATTEMPTS = 10
WINDOW_SECONDS = 15 * 60
KEY_PREFIX = "login_attempts:"


def _client_address(request: Request) -> str:
    # The public demo arrives through one proxy (ngrok), which appends the
    # caller's address to X-Forwarded-For. Anything before that last entry
    # was written by the caller, so only the last one counts.
    forwarded = ",".join(request.headers.getlist("x-forwarded-for"))
    address = forwarded.split(",")[-1].strip()
    if not address:
        address = request.client.host if request.client else "unknown"
    try:
        ip = ipaddress.ip_address(address)
    except ValueError:
        return address[:64]
    # One IPv6 subscriber usually holds a whole /64 and can switch between its
    # addresses freely, so the block counts as one caller.
    if ip.version == 6:
        return str(ipaddress.ip_network(f"{ip}/64", strict=False))
    return str(ip)


def attempt_key(request: Request, email: str) -> str:
    digest = hashlib.sha256(email.strip().lower().encode("utf-8")).hexdigest()
    return f"{KEY_PREFIX}{_client_address(request)}:{digest[:16]}"


def register_attempt(key: str) -> int | None:
    """Count one attempt. Returns the seconds to wait if it is over the limit.

    Counting before the password is checked keeps a burst of parallel
    requests from all getting through.
    """
    try:
        pipe = get_redis().pipeline()
        pipe.set(key, 0, ex=WINDOW_SECONDS, nx=True)
        pipe.incr(key)
        pipe.ttl(key)
        _, count, ttl = pipe.execute()
    except RedisError:
        logger.warning("Login throttle unavailable: could not reach Redis")
        return None
    return max(ttl, 1) if count > MAX_ATTEMPTS else None


def clear_attempts(key: str) -> None:
    try:
        get_redis().delete(key)
    except RedisError:
        logger.warning("Login throttle unavailable: could not clear the count")
