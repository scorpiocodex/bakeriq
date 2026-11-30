"""Prepares throwaway data for the demo video. Run inside the api container:

    docker compose exec -T -e PYTHONPATH=/app api python - < docs/video-src/prep-demo-data.py

Prints one JSON line starting with "DEMO:" with the tokens the recorder needs.
Nothing here sends a WhatsApp message. Cart tokens last 30 minutes, so run this right
before recording. The fake pending registration is removed by cleanup-demo-data.py.
"""
import json
import logging

logging.disable(logging.CRITICAL)

from sqlalchemy import text

from app.core.database import SessionLocal
from app.models.customer import Customer
from app.models.pending_registration import PendingRegistration
from app.services import cart_cache
from app.services import registration_token_service as reg_tokens
from app.services import token_service as tokens

FAKE_PHONE = "+919876500000"

db = SessionLocal()

# Cart for "Demo Customer": 2 Veg Puff + 3 Ladoo, saved so the cart opens pre-filled.
demo = db.query(Customer).filter(Customer.name == "Demo Customer").first()
anita = db.query(Customer).filter(Customer.name == "Anita Menon").one()
products = {r[0]: str(r[1]) for r in db.execute(text("select name, id from products where name in ('Veg Puff','Ladoo')"))}

cart_owner = demo or anita
cart = tokens.issue_token(db, customer=cart_owner, kind="new")
cart_cache.save_cart(cart.token, {
    "customer_id": str(cart_owner.id),
    "kind": "new",
    "items": [
        {"product_id": products["Veg Puff"], "quantity": 2},
        {"product_id": products["Ladoo"], "quantity": 3},
    ],
})
invoice = tokens.issue_token(db, customer=anita, kind="invoice")
register_token, _ = reg_tokens.issue_token(db, phone=FAKE_PHONE)

# A fake pending registration for the Approvals scene (no notification is sent).
db.execute(text("delete from pending_registrations where phone=:p"), {"p": FAKE_PHONE})
db.add(PendingRegistration(
    phone=FAKE_PHONE, name="Demo Customer", status="awaiting_approval",
    address_line_1="12 MG Road", address_line_2="Near Demo Junction",
    city="Kochi", state="Kerala", pincode="682020",
))
db.commit()
print("DEMO:" + json.dumps({"cart": cart.token, "invoice": invoice.token, "register": register_token,
                            "cart_owner": cart_owner.name}))
