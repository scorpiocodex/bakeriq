"""Shows (and, only with --yes, removes) everything BakeriQ knows about ONE phone number.

Used by demo.bat check (read-only) and demo.bat reset. Run inside the api container:

    docker compose exec -T -e PYTHONPATH=/app api python - +919XXXXXXXXX [--yes]

Without --yes nothing is changed. With --yes it deletes, for that phone only: the customer and
their default orders, orders (and order items), conversations and messages, web-app links,
pending registrations and registration links. Stock is not restored (demo products do not
track stock). Prints one line starting with "STATE:" or "DELETED:" containing JSON.
"""
import json
import logging
import sys

logging.disable(logging.CRITICAL)

from sqlalchemy import text

from app.core.database import SessionLocal

phone = sys.argv[1].replace("whatsapp:", "").replace(" ", "")
do_delete = "--yes" in sys.argv
if not phone.startswith("+") or len(phone) < 8:
    print("ERROR: give the phone in international format, e.g. +919876543210")
    sys.exit(2)

db = SessionLocal()
P = {"p": phone}


def scalar(sql):
    return db.execute(text(sql), P).scalar() or 0


cust = db.execute(text("select id, name from customers where primary_phone=:p or secondary_phone=:p"), P).fetchall()
ids = [str(c[0]) for c in cust]
state = {
    "phone": phone,
    "customers": [c[1] for c in cust],
    "orders": 0,
    "pending_registration": scalar("select count(*) from pending_registrations where phone=:p"),
    "pending_status": [r[0] for r in db.execute(text("select status from pending_registrations where phone=:p"), P)],
    "messages": scalar("select count(*) from conversation_messages m join conversations c on c.id=m.conversation_id where c.phone=:p"),
    "registration_links": scalar("select count(*) from registration_tokens where phone=:p"),
}
if ids:
    state["orders"] = db.execute(text("select count(*) from orders where customer_id = any(cast(:ids as uuid[]))"), {"ids": ids}).scalar() or 0

if not do_delete:
    print("STATE:" + json.dumps(state))
    sys.exit(0)

deleted = {}
if ids:
    arr = {"ids": ids}
    deleted["orders"] = db.execute(text("delete from orders where customer_id = any(cast(:ids as uuid[]))"), arr).rowcount
db.execute(text("delete from conversations where phone=:p"), P)  # messages cascade
deleted["pending_registrations"] = db.execute(text("delete from pending_registrations where phone=:p"), P).rowcount
deleted["registration_links"] = db.execute(text("delete from registration_tokens where phone=:p"), P).rowcount
if ids:
    deleted["customers"] = db.execute(text("delete from customers where id = any(cast(:ids as uuid[]))"), {"ids": ids}).rowcount
db.commit()
print("DELETED:" + json.dumps(deleted))
