"""Pydantic schemas for the User domain."""

from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator


class UserBase(BaseModel):
    """Shared fields between create / update / read."""

    email: EmailStr
    full_name: str | None = None


class UserCreate(UserBase):
    """Used on POST /register — adds password."""

    password: str = Field(min_length=8, max_length=72)

    @field_validator("password")
    @classmethod
    def fits_bcrypt(cls, value: str) -> str:
        # bcrypt reads only the first 72 bytes. max_length counts characters,
        # so non-Latin text or emoji could pass it and be cut off silently.
        if len(value.encode("utf-8")) > 72:
            raise ValueError("Password must be at most 72 bytes")
        return value


class UserOut(UserBase):
    """What we send back to the client. Note: no password_hash."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    is_active: bool
    is_superuser: bool
    created_at: datetime
