"""Removes the throwaway rows prep-demo-data.py created. Run inside the api container:

    docker compose exec -T -e PYTHONPATH=/app api python - < docs/video-src/cleanup-demo-data.py
"""
import logging

logging.disable(logging.CRITICAL)

from sqlalchemy import text

from app.core.database import SessionLocal

FAKE_PHONE = "+919876500000"
db = SessionLocal()
a = db.execute(text("delete from pending_registrations where phone=:p and status='awaiting_approval'"), {"p": FAKE_PHONE}).rowcount
b = db.execute(text("delete from registration_tokens where phone=:p"), {"p": FAKE_PHONE}).rowcount
db.commit()
print(f"removed pending={a} registration_tokens={b}")
