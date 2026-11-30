import html, json, os, sys, pathlib

transcript = json.load(open(sys.argv[1], encoding="utf-8"))
OUT = pathlib.Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)

# index real messages by (dir, text) so every bubble below is taken from the log
real = {}
for m in transcript["messages"]:
    text = m.get("rendered") or m["body"] or ""
    real.setdefault((m["dir"], text.strip()), m["t"])


def ist(utc_iso):
    h, mi = int(utc_iso[11:13]), int(utc_iso[14:16])
    mi += 30
    h += 5 + mi // 60
    mi %= 60
    h %= 24
    ap = "am" if h < 12 else "pm"
    return f"{(h % 12) or 12}:{mi:02d} {ap}"


FAKE_PHONE = '+919876500000'

def fmt(t):
    REAL = os.environ.get('REAL_PHONE')
    if REAL:
        t = t.replace(REAL, FAKE_PHONE)
    t = html.escape(t)
    import re
    t = re.sub(r"\*(.+?)\*", r"<b>\1</b>", t)
    return t.replace("\n", "<br>")


def bubble(direction, text, buttons=None, when=None):
    key = ("inbound" if direction == "in" else "outbound", text.strip())
    ts = when or real.get(key)
    assert ts, f"message not found in log: {text[:50]!r}"
    cls = "out" if direction == "in" else "bot"   # customer = right, bot = left
    btns = "".join(f'<div class="btn">{html.escape(b)}</div>' for b in (buttons or []))
    return f'<div class="row {cls}"><div class="bub">{fmt(text)}<span class="t">{ist(ts)}</span></div>{("<div class=btns>"+btns+"</div>") if btns else ""}</div>'


CSS = """
*{box-sizing:border-box;margin:0}
body{width:390px;height:844px;font-family:'Segoe UI',Roboto,Arial,sans-serif;background:#ECE5DD;display:flex;flex-direction:column;overflow:hidden}
.hd{background:#075E54;color:#fff;padding:14px 16px;display:flex;align-items:center;gap:12px;flex:none}
.av{width:38px;height:38px;border-radius:50%;background:#DD6012;display:flex;align-items:center;justify-content:center;font-weight:700}
.nm{font-weight:600;font-size:16px}.sub{font-size:12px;opacity:.8}
.chat{flex:1;padding:14px 12px;display:flex;flex-direction:column;gap:8px;overflow:hidden}
.day{align-self:center;background:#E1F2FB;color:#54656f;font-size:11.5px;padding:4px 10px;border-radius:8px}
.row{max-width:84%;display:flex;flex-direction:column;gap:3px}
.row.out{align-self:flex-end;align-items:flex-end}
.row.bot{align-self:flex-start}
.bub{padding:7px 9px 5px;border-radius:8px;font-size:14.2px;line-height:1.35;color:#111;background:#fff;box-shadow:0 1px .5px rgba(0,0,0,.13)}
.out .bub{background:#D9FDD3}
.t{float:right;margin:6px 0 0 10px;font-size:10.5px;color:#667781}
.btns{display:flex;flex-direction:column;gap:3px;width:100%}
.btn{background:#fff;color:#027EB5;text-align:center;font-weight:600;font-size:14px;padding:9px;border-radius:8px;box-shadow:0 1px .5px rgba(0,0,0,.13)}
.ft{flex:none;background:#F0F2F5;padding:10px 14px;color:#8696a0;font-size:14px}
"""

def page(name, title, items):
    body = "".join(items)
    doc = f"""<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body>
<div class="hd"><div class="av">B</div><div><div class="nm">BakeriQ</div><div class="sub">Twilio WhatsApp sandbox</div></div></div>
<div class="chat"><div class="day">29 Nov 2026</div>{body}</div><div class="ft">Message</div></body></html>"""
    (OUT / f"{name}.html").write_text(doc, encoding="utf-8")


T = transcript["templates"]
B = lambda k: T[k]["buttons"]

page("chat1-register", "", [
    bubble("in", "Hi"),
    bubble("bot", "Welcome to BakeriQ! Tap the button to register.", B("bakeriq_registration_link")),
])
page("chat2-owner-approval", "", [
    bubble("bot", "New registration:\nDemo Customer — " + os.environ.get("REAL_PHONE", "") + "\n\nTap to review on the dashboard.", B("bakeriq_owner_notification")),
    bubble("bot", "Good news Demo — you're approved!\n\nYou can start ordering now.", B("bakeriq_approved")),
])
menu = next(m for m in transcript["messages"] if m["dir"] == "outbound" and (m.get("rendered") or "").startswith("*Today's menu*"))["rendered"]
page("chat3-greeting-menu", "", [
    bubble("in", "Hi"),
    bubble("bot", "Hi Demo! How can we help today?", B("bakeriq_greeting"), when=real[("outbound", "Hi Demo! How can we help today?")]),
    bubble("in", "Menu"),
    bubble("bot", menu),
])
page("chat4-freetext-order", "", [
    bubble("in", "2 veg puff and 3 ladoo please"),
    bubble("bot", "I understood your order:\n• Veg Puff × 2 — ₹36.00\n• Ladoo × 3 — ₹45.00\n\nTotal: ₹81.00"),
    bubble("bot", "Tap to review and confirm your order:", B("bakeriq_cart_link"), when=[m["t"] for m in transcript["messages"] if m.get("rendered") == "Tap to review and confirm your order:"][0]),
])
conf = "Order #79c4273c confirmed!\n\n• 2 × Veg Puff — ₹36\n• 3 × Ladoo — ₹45\n\nTotal: ₹81\n\nWe'll send updates as your order progresses."
page("chat5-confirm-status-invoice", "", [
    bubble("bot", conf, B("bakeriq_order_confirmation")),
    bubble("in", "Status"),
    bubble("bot", "*Order #79c4273c*\nPlaced: 08:25 AM, 29 Nov\n\n📥 Received — we're getting started\n\nWe'll start preparing it shortly."),
    bubble("in", "Invoice"),
    bubble("bot", "Here's your latest invoice:", B("bakeriq_invoice_link")),
])
carts = [m["t"] for m in transcript["messages"] if m.get("rendered") == "Tap to review and confirm your order:"]
page("chat6-reorder-fallback", "", [
    bubble("in", "Reorder last"),
    bubble("bot", "Tap to review and confirm your order:", B("bakeriq_cart_link"), when=carts[-1]),
    bubble("in", "do you deliver on sundays?"),
    bubble("bot", "Sorry, I didn't catch that."),
    bubble("bot", "What would you like to do next?", B("bakeriq_nav"), when=[m["t"] for m in transcript["messages"] if m.get("rendered") == "What would you like to do next?"][-1]),
])
print("ok", sorted(p.name for p in OUT.glob("*.html")))
