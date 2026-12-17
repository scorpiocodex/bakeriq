"""Password hashing and JWT helpers."""

from datetime import datetime, timedelta, timezone
from typing import Any

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from jwt import PyJWTError

from app.core.config import settings

# OWASP's Argon2id baseline. Hash the entire UTF-8 password.
_PASSWORD_HASHER = PasswordHasher(time_cost=2, memory_cost=19 * 1024, parallelism=1)


def get_password_hash(password: str) -> str:
    """One-way hash with a fresh salt. Returns the encoded string."""
    return _PASSWORD_HASHER.hash(password)


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify a full password with Argon2id."""
    # Legacy bcrypt hashes cannot tell us whether part of the password was
    # discarded. Require an operator reset instead of trusting those hashes.
    if not hashed_password.startswith("$argon2id$"):
        return False
    try:
        return _PASSWORD_HASHER.verify(hashed_password, plain_password)
    except (InvalidHashError, VerificationError, UnicodeError):
        return False


def create_access_token(
    subject: str | Any,
    expires_delta: timedelta | None = None,
) -> str:
    """Build a signed JWT.

    Claims:
      sub — subject (user id as a string)
      iat — issued at (server time)
      exp — expiry (server time + delta)
    """
    if expires_delta is None:
        expires_delta = timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)

    now = datetime.now(timezone.utc)
    to_encode = {
        "sub": str(subject),
        "iat": now,
        "exp": now + expires_delta,
    }
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def decode_token(token: str) -> dict | None:
    """Verify signature and return claims, or None if invalid/expired."""
    try:
        return jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except PyJWTError:
        return None
