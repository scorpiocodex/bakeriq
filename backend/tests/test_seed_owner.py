"""Seeded owner credentials exercised through the dashboard auth API."""

import pytest
from app.core.security import get_password_hash
from app.models import User

from scripts import seed_phase_2

OWNER_EMAIL = "owner@bakeriq.com"
OLD_PASSWORD = "bakeriqowner"
NEW_PASSWORD = "local-regression-test-password"


def _login(client, password):
    return client.post(
        "/api/v1/auth/login", data={"username": OWNER_EMAIL, "password": password}
    )


def _assert_superuser_login(client):
    login = _login(client, NEW_PASSWORD)
    assert login.status_code == 200
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
    response = client.post(
        "/api/v1/auth/register",
        headers=headers,
        json={"email": "staff@example.com", "password": "staff-test-password"},
    )
    assert response.status_code == 201


def test_seeded_owner_uses_supplied_password(client, db_session, monkeypatch):
    monkeypatch.setenv("BAKERIQ_OWNER_PASSWORD", NEW_PASSWORD)
    monkeypatch.setattr(seed_phase_2, "SessionLocal", lambda: db_session)
    monkeypatch.setattr(seed_phase_2.settings, "ENVIRONMENT", "test")
    monkeypatch.setattr("sys.argv", ["seed_phase_2"])
    assert seed_phase_2.main() == 0

    # A routine reseed preserves the working credential.
    monkeypatch.setenv("BAKERIQ_OWNER_PASSWORD", "different-regression-test-password")
    seed_phase_2._seed_admin_user(db_session)
    db_session.commit()
    assert _login(client, OLD_PASSWORD).status_code == 401
    _assert_superuser_login(client)


def test_seed_rejects_published_password(db_session, monkeypatch):
    monkeypatch.setenv("BAKERIQ_OWNER_PASSWORD", OLD_PASSWORD)
    with pytest.raises(SystemExit, match="old published seed password"):
        seed_phase_2._seed_admin_user(db_session)
    assert db_session.query(User).count() == 0


def test_old_owner_is_blocked_until_rotated(client, db_session, monkeypatch):
    owner = User(
        email=OWNER_EMAIL,
        password_hash=get_password_hash(OLD_PASSWORD),
        is_active=True,
        is_superuser=True,
    )
    db_session.add(owner)
    db_session.commit()
    owner_id = owner.id
    assert _login(client, OLD_PASSWORD).status_code == 401

    monkeypatch.setenv("BAKERIQ_OWNER_PASSWORD", NEW_PASSWORD)
    monkeypatch.setattr(seed_phase_2, "SessionLocal", lambda: db_session)
    monkeypatch.setattr(seed_phase_2.settings, "ENVIRONMENT", "production")
    monkeypatch.setattr("sys.argv", ["seed_phase_2", "--rotate-owner-password"])
    assert seed_phase_2.main() == 0

    assert db_session.query(User).one().id == owner_id
    assert _login(client, OLD_PASSWORD).status_code == 401
    _assert_superuser_login(client)
