# Interview-day checklist

The setup: the **emulator** is the customer, **your main phone** is the owner, the **laptop** runs everything.

## Tonight (about 20 minutes)

1. Finish WhatsApp in the emulator (the optional email step can be skipped).
2. Join the Twilio sandbox from **both** WhatsApps. Console > Messaging > Try it out > Send a WhatsApp message
   shows `join <two-words>`. Send it to +1 415 523 8886 from the emulator and from your main phone.
3. Save the customer number once: `demo.bat customer -Phone +91XXXXXXXXXX`.
4. Run `demo.bat`, then `demo.bat check`. Every line should say OK.
5. **Rehearse once end to end** with `MOBILE-DEMO.md`: Hi in the emulator, Register, approve, order, status, invoice.
6. Afterwards run `demo.bat reset` (type YES) so tomorrow's demo starts with a brand-new buyer.
7. Leave the laptop charged. `demo.bat stop` when finished; nothing is lost.

## Tomorrow, 30 minutes before

1. Plug in the laptop. Close heavy apps and extra browser tabs (the emulator needs about 3 GB of memory).
2. Double-click `demo.bat` and wait for "All set". If the phone's picture freezes: `demo.bat emulator -ColdBoot`.
3. Send the `join` code again from both WhatsApps if more than 2 days have passed.
4. Open: the deck (`docs\BakeriQ-workflows.pptx`), the dashboard (`http://localhost:5173/app/`, signed in), the emulator window.
5. Keep your phone nearby for the owner alert, or plan to approve from the dashboard instead.
6. If you sent a test message, run `demo.bat reset` again so the audience sees onboarding from scratch.

## If you must use their PC

Run `demo.bat pack` the night before and follow `OTHER-PC.md`. It needs preparation time on their PC.

## During the interview

- Slides first (about 3 minutes): slides 2 to 8 (what, the need, the purpose, how it works, the Twilio and WhatsApp choices).
- Then the live demo from `MOBILE-DEMO.md`. The audience sees the emulator (buyer) and the dashboard (owner).
- Slide 18 ("What's left to go live") is your honest close.
- The free-text order takes 10 to 15 seconds (a local model reads it). Use the pause to explain that step.

## If something fails

| Problem | Do this |
|---|---|
| The bot does not reply | `demo.bat check`. Re-send the `join` code. Look at `http://127.0.0.1:4040` for the incoming message. |
| A message in the emulator sits on a clock icon | `demo.bat emulator -Reconnect`, wait 30 seconds. |
| Emulator is frozen or glitchy | `demo.bat emulator -ColdBoot`. |
| The owner alert does not arrive on your phone | Approve from the dashboard Approvals page; the buyer still gets "you're approved". |
| WhatsApp itself misbehaves | Play the video `docs\BakeriQ-demo.mp4` (about 3 minutes, narrated) and walk through the deck. |
| Laptop is slow | `demo.bat stop`, then `demo.bat -NoEmulator` and demo from the deck and the video. |

Know before they ask (found while testing):
- The cart page and the confirmation card say "We'll send updates as your order progresses", and the status reply says
  "You'll get a message when it's ready". Push updates are **not built**: a buyer gets the status when they tap
  **Order status**. Say it plainly: on-demand status works; automatic status messages are on the roadmap.
- The owner alert goes to your real phone (OWNER_WHATSAPP_PHONE). The buyer gets "you're approved" when you approve.
- The first link tap in the emulator shows two one-time prompts (WhatsApp's browser notice, ngrok's Visit Site). They were
  already accepted on this emulator, but may reappear after a wipe.

Talking points if asked: why Twilio (the official bridge to WhatsApp), why WhatsApp (buyers already order there), why a local
model (no AI cost, runs on this laptop), and what is left to go live (slide 18).
