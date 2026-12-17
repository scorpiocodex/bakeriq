"""The first-account script (scripts/create_owner.py)."""

import pytest
from app.core.security import verify_password
from app.models import User
from pydantic import ValidationError
from scripts import create_owner as create_owner_script
from scripts.create_owner import OwnerExistsError, create_owner


def test_creates_an_active_superuser(db_session):
    user = create_owner(
        db_session,
        email="first@bakeriq.com",
        full_name="First Owner",
        password="a-good-password",
    )
    assert user.is_superuser is True
    assert user.is_active is True
    assert user.password_hash != "a-good-password"
    assert verify_password("a-good-password", user.password_hash)


def test_created_owner_can_register_further_accounts(client, db_session):
    create_owner(
        db_session,
        email="first@bakeriq.com",
        full_name=None,
        password="a-good-password",
    )
    token = client.post(
        "/api/v1/auth/login",
        data={"username": "first@bakeriq.com", "password": "a-good-password"},
    ).json()["access_token"]
    r = client.post(
        "/api/v1/auth/register",
        json={
            "email": "staff@bakeriq.com",
            "full_name": "Staff",
            "password": "another-password",
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert r.status_code == 201


def test_refuses_an_existing_email(db_session):
    create_owner(
        db_session,
        email="first@bakeriq.com",
        full_name=None,
        password="a-good-password",
    )
    with pytest.raises(OwnerExistsError):
        create_owner(
            db_session,
            email="first@bakeriq.com",
            full_name=None,
            password="different-password",
        )


def test_applies_the_same_password_rules_as_the_api(db_session):
    with pytest.raises(ValidationError):
        create_owner(
            db_session, email="first@bakeriq.com", full_name=None, password="short"
        )


def test_password_reset_replaces_legacy_hash(client, db_session, monkeypatch):
    email = "staff@bakeriq.com"
    user = User(
        email=email,
        full_name="Staff",
        # bcrypt 4.2.0 hash of the synthetic fixture password below.
        password_hash="$2b$12$csI/k52l7NntYCrVlH9V3.09sfPm1SlnhrZ7Ac4vcL88peFrAgtbm",
    )
    db_session.add(user)
    db_session.commit()
    user_id = user.id

    def login(password):
        return client.post(
            "/api/v1/auth/login", data={"username": email, "password": password}
        )

    assert login("legacy-fixture-password").status_code == 401
    password = "🔑" * 72
    monkeypatch.setenv("BAKERIQ_OWNER_PASSWORD", password)
    monkeypatch.setattr(create_owner_script, "SessionLocal", lambda: db_session)
    assert create_owner_script.main(["--email", email, "--reset-password"]) == 0

    updated = db_session.get(User, user_id)
    assert updated.full_name == "Staff"
    assert updated.is_superuser is False
    assert login(password).status_code == 200
    assert login("legacy-fixture-password").status_code == 401
