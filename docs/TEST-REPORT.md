# End-to-end test report (30 November 2026)

Everything below was run for real: the emulator's WhatsApp (customer number) talking to the Twilio sandbox, the ngrok tunnel,
the bot, the local AI model, and the owner dashboard. Each step was checked in the app, the database and Twilio's message log.

## The customer journey

| # | Step | Result |
|---|---|---|
| 1 | Unknown number sends "Hi" from the emulator | Pass. Delivered; bot replied with the "Register now" card |
| 2 | Tap "Register now" | Pass. Opens the registration form in WhatsApp's browser; phone number locked to the sender |
| 3 | Fill the form (name, address, city, pincode) | Pass |
| 4 | Submit | Pass. Pending registration created; owner alert delivered to the owner's phone |
| 5 | Owner approves on the dashboard | Pass. Customer record created; "you're approved" card delivered to the emulator |
| 6 | "Hi" and "Menu" | Pass. Greeting buttons; today's menu with prices |
| 7 | Free text: "2 veg puff and 3 ladoo please" | Pass. Local model read it in about 15 s; echo with total 81 and an "Open cart" button |
| 8 | Open cart; use the +/- buttons | Pass. Pre-filled; total followed (81, 96, 81) |
| 9 | Confirm and place the order | Pass. Order saved (2 items, total 81); confirmation card delivered |
| 10 | Owner marks the order Preparing | Pass (database and dashboard) |
| 11 | Tap the real "Order status" button | Pass. Replied "Preparing - being made now" |
| 12 | Tap "Invoice", then "View invoice" | Pass. Invoice with bill-to, items and total |
| 13 | "Reorder last", "New order", and an off-topic message | Pass. Cart links; "Sorry, I didn't catch that" plus buttons |

## Other checks

| Area | Result |
|---|---|
| All 8 dashboard pages | Pass. No console errors, no failed requests. Billing included the new order (1,699 + 81 = 1,780) |
| Backend test suite | Pass. 418 passed |
| `demo.bat help`, `customer`, `emulator -FitOnly` | Pass |
| `demo.bat reset` | Pass. Cancel path leaves data alone; YES removed only the demo customer (8 sample customers and 6 orders untouched) |
| `demo.bat stop` then `demo.bat` (cold start) | Pass. Everything down, then everything up in 41 s; emulator's WhatsApp reconnected by itself and the bot answered |
| `demo.bat check` | Pass. All lines OK |
| Deck (41 slides) and video | Rebuilt, validated |

## Bug found and fixed

The order panel on the dashboard showed Total as a dash. It read `order.total` while the API returns `total_amount`
(one line in `frontend/src/components/OrderDetailPanel.jsx`). Fixed and verified: the panel now shows the total.
The deck's screenshot and the video scene were refreshed.

## Not built, and wording that over-promises

- Push status updates to the buyer are not built. The cart-confirmation page and card say "We'll send updates as your order progresses",
  and the status reply says "You'll get a message when it's ready". Only on-demand status (the "Order status" button) works.
- The bot does not issue "edit cart" links (the page exists but is unreachable from WhatsApp).

## Not tested

- `demo.bat phone` (it rewrites `.env` and recreates the containers), `demo.bat -Rebuild`, `demo.bat emulator -Wipe`.
- The owner alert was confirmed delivered by Twilio, but not seen on the owner's phone screen.
- Anything involving a real, non-sandbox WhatsApp sender.

## Things to remember

- Twilio sandbox: 50 messages a day; each full run uses about 17. The join lasts 72 hours.
- The emulator's WhatsApp account is on a spare number registered on an emulator. WhatsApp may restrict such accounts; keep the video as a backup.
