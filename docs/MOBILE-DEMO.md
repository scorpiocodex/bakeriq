# Live demo on a phone (WhatsApp)

A script for showing BakeriQ working for real: you play the buyer on a phone, and the owner's
dashboard runs on the laptop. About 8 to 10 minutes. Every message below is real: it goes
through Twilio and your ngrok tunnel to the bot.

> **No phone with you?** Use the Android emulator instead: see [EMULATOR-DEMO.md](EMULATOR-DEMO.md). The script below is the same.

## Before the audience arrives (5 minutes)

1. **Start everything:** double-click `demo.bat`. Wait for "Ready".
2. **Run the check:** double-click `demo.bat check`. Every line should say OK. It sends nothing.
3. **Twilio webhook (once, then it stays):** Twilio Console > Messaging > Try it out > Send a WhatsApp
   message > Sandbox settings. "When a message comes in" must be
   `https://deepen-unclaimed-landed.ngrok-free.dev/api/v1/webhooks/twilio`, method POST. The check prints it.
4. **Join the sandbox from the demo phone:** WhatsApp `+1 415 523 8886` with your `join <two-words>`
   code. It lasts 72 hours. Save the contact as "BakeriQ demo".
5. **Pick your starting point** (the check tells you what the bot knows about the phone):
   - *Unknown number* means the demo starts with onboarding (best for a first-time audience).
   - *Already a customer* means you can start at "Ordering", or run `demo.bat reset`
     (asks you to type YES) to make the phone a brand-new number again.
6. **Laptop:** open `http://localhost:5173/app/` and sign in as the owner
   (`owner@bakeriq.com` and the password you chose). A database restored from an older copy still has the
   old published password, which is refused: [set a new one](DEVELOPMENT.md#rotating-the-old-seeded-owner-password) first.
   Keep the Approvals page and `http://127.0.0.1:4040` (ngrok inspector) in tabs.
7. **Phone:** turn on do-not-disturb so nothing else interrupts, and keep the screen awake.

## The script

*You* = the phone (buyer). *Laptop* = the owner's dashboard.

### Part 1: A new buyer joins (about 3 minutes)

| # | You do | What appears | What to say |
|---|---|---|---|
| 1 | Phone: send **Hi** to the BakeriQ chat | Card: "Welcome to BakeriQ! Tap the button to register." with **Register now** | "An unknown number gets a one-tap registration. No app, no password." |
| 2 | Tap **Register now** | The registration form opens in the phone browser | "The phone number comes from WhatsApp and is locked." |
| 2a | First time only | WhatsApp shows "Securely browse this business website": tap **Continue**. Then an ngrok page says "You are about to visit...": tap **Visit Site** | "WhatsApp opens business links in its own browser. The ngrok page is the free tier; a real domain removes it." |
| 3 | Fill in a name and an address, tap **Submit registration** | "Registration submitted!" | "The owner is alerted." |
| 4 | Back in WhatsApp | A card arrives: "New registration: Name: "<name>" ... Tap to review on the dashboard." with **Open dashboard** | "The alert goes to the owner's phone (your main number). With the emulator as the buyer, show it on your real phone, or skip it and approve from the dashboard." |
| 5 | Laptop: **Approvals** page > **Approve** | Phone gets "Good news <name> - you're approved!" with **New order** and **Menu** | "One tap turns a stranger into a customer." |

### Part 2: Ordering (about 4 minutes)

| # | You do | What appears | What to say |
|---|---|---|---|
| 6 | Send **Hi** | Greeting with **Reorder last**, **New order**, **Order status** | "Buttons, not commands to remember." |
| 7 | Tap **Menu** (or type it) | Today's menu with prices | "Straight from the owner's product list." |
| 8 | Type: `2 veg puff and 3 ladoo please` | After about 10 to 15 seconds: "I understood your order: Veg Puff x 2, Ladoo x 3, Total 81" plus **Open cart** | "That is free text. A local AI model reads it, and a matcher checks it against the real menu. No cloud AI cost." |
| 9 | Tap **Open cart** | The cart is already filled in | "No login. The link is the credential and lasts 30 minutes." |
| 10 | Change a quantity or add an item, then tap **Confirm & place order** | "Order placed!" | "The buyer confirms; the bot never guesses silently." |
| 11 | Back in WhatsApp | Confirmation card with the items and total, buttons **Order status**, **Invoice**, **New order**. Your own phone gets the new-order alert | "I hear about the order without watching a screen." |

### Part 3: The owner and the invoice (about 2 minutes)

| # | You do | What appears | What to say |
|---|---|---|---|
| 12 | Laptop: **Orders** > open the new order > **Mark as Preparing** | Status badge changes; the buyer gets "we've started preparing your order" | "The buyer is told without anyone typing." |
| 13 | Phone: tap **Order status** | "Preparing - being made now" | "Buyers can check without calling." |
| 14 | Phone: tap **Invoice**, then **View invoice** | The invoice opens in the browser | "Per customer, per day, from a button." |

### Optional extras (30 seconds each)

- Tap **Reorder last**: the cart opens with the previous order pre-filled.
- Type something off-topic, such as `do you deliver on sundays?`: "Sorry, I didn't catch that" plus the three
  buttons, so the buyer is never left in silence.
- Laptop: **Billing** > pick a customer > the invoice, then **Inventory** for the chef's prep list.

## Budget and timing

- A full run sends about 14 messages from the sandbox. The sandbox allows 50 a day, so about three runs.
- The free-text order is the slowest step (10 to 15 seconds). Fill the gap by explaining the AI step.

## If something goes wrong

| Symptom | Likely cause | Fix |
|---|---|---|
| No reply to **Hi** | Sandbox join expired, or the webhook is not set | Re-send the join code. Check the Sandbox settings URL. Look at `http://127.0.0.1:4040`: you should see a POST arrive. |
| Inspector shows the POST but a 403 | `PUBLIC_BASE_URL` in `.env` differs from the tunnel | Run `demo.bat check`, make it match, then `docker compose restart api worker`. |
| Free-text order gets "didn't catch that" | Ollama not running or the model is missing | `demo.bat check`, then `ollama pull llama3.2:3b`. |
| "Link no longer valid" | Cart link older than 30 minutes, or already used | Type **New order** or **Reorder last** for a fresh link. |
| ngrok "Visit Site" page | Free-tier warning on first visit | Tap **Visit Site**. |
| Buttons do nothing | Old button cards point at an old tunnel address | Use the same ngrok domain every time (the launcher does). |
| Nothing at all works | Stack is down | `demo.bat`, then `demo.bat check`. |

## Reset and stop

- **Replay onboarding:** `demo.bat reset`. It lists what it found for the demo phone, then deletes only that
  phone's customer, orders, chat log and registrations after you type YES. Other customers are untouched.
- **Finished:** `demo.bat stop` closes the tunnel and stops the containers. Data is kept.
