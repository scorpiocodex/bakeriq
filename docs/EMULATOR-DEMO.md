# Phone demo without a phone (Android emulator)

When your real phone is not with you, an Android emulator on the laptop plays the buyer. It is a
phone-shaped window with its own WhatsApp account, joined to the Twilio sandbox, so the demo in
`MOBILE-DEMO.md` runs exactly the same.

**Two numbers, two roles.** The emulator's number is the **customer** (the buyer who registers and orders).
Your **main number stays the owner**: the "New registration" alert and any updates arrive on your real phone,
and you can also approve from the dashboard on the laptop. Both numbers must have joined the Twilio sandbox.

What is set up on this machine:

- Android emulator and a phone called **BakeriQ_Phone** (Pixel 6, Android 14, with Google Play), in `%USERPROFILE%\Android\Sdk`.
- `demo.bat emulator` / `demo.bat emulator -Stop`, and `demo.bat` to start everything at once.
- `demo.bat customer` to remember the customer's number, which `demo.bat check` and `demo.bat reset` then use.

## One-time setup (about 20 minutes)

You need: a **spare number with no WhatsApp account** (it receives one SMS or voice code), and a Google
account for the Play Store (a throwaway one is fine).

1. **Start the phone:** double-click `demo.bat emulator`. The first boot takes a few minutes. (Tip: during this one-time setup you can stop the demo stack with `demo.bat stop` to free memory, then start it again with `demo.bat`.)
2. **Install WhatsApp:** in the emulator open the Play Store, sign in, search for WhatsApp, install. On a brand-new phone the Play Store first updates a queue of Google apps and Google Play services, so WhatsApp can sit at "Pending" for several minutes. That is normal.
3. **Register it with the spare number** (not your main number): open WhatsApp, agree, enter the spare number,
   and enter the code that arrives by SMS or voice call on that number. Put that SIM in any phone to read it.
   Choose a profile name such as "Demo Buyer".
4. **Join the Twilio sandbox from the emulator:** Twilio Console > Messaging > Try it out > Send a WhatsApp
   message shows your `join <two-words>` code. In the emulator's WhatsApp, send it to **+1 415 523 8886**,
   and save that contact as "BakeriQ demo". The join lasts 72 hours; send the code again when it expires.
5. **Tell the launcher the customer's number:** `demo.bat customer -Phone +91XXXXXXXXXX` (the number you just
   registered). `demo.bat check` and `demo.bat reset` use it. Owner alerts keep going to your main number.
   Your main number must have joined the sandbox too: send the same `join <two-words>` code from your phone
   (or, if the phone is not with you, approve registrations from the dashboard instead).
6. Close the emulator window when done. It saves its state, so WhatsApp stays logged in and the next start is quick.

If WhatsApp refuses to register on the emulator (some versions block emulators; this can't be checked in advance),
the fallback is to register the spare number on a real phone first, then link the emulator to it from WhatsApp's
"Link to existing account" option on the emulator's welcome screen. Use WhatsApp's own help for the current steps.

## Every demo (2 minutes)

1. Double-click `demo.bat`. It starts everything, including the phone, and runs the readiness check at the end.
2. Read the check at the end of the start (re-run it any time with `demo.bat check` in a terminal). It also confirms the emulator is up and has WhatsApp.
3. Run the demo from `MOBILE-DEMO.md` in the emulator window. The buyer is the emulator's number, so for a
   fresh new-buyer story run `demo.bat reset` first (it uses the saved customer number and asks you to type YES).

## Tips for the audience

- The window is fitted to your screen automatically. To make it bigger for a projector, drag its corner (it keeps its proportions); `demo.bat emulator -FitOnly` puts it back. The laptop keyboard types into it.
- Show taps for the audience: `%USERPROFILE%\Android\Sdk\platform-tools\adb shell settings put system show_touches 1`
- Screenshot: the camera icon in the emulator toolbar. Screen recording: the "..." menu > Record and Playback.
- Links from WhatsApp open in the emulator's Chrome, through the ngrok address. The first time, tap **Visit Site**.
- **Privacy:** signing in to Google on the phone can sync your real contacts into WhatsApp. Contacts access was switched off for WhatsApp in the emulator (so only the Twilio chat shows). Do not tap "Sync contacts". For extra safety remove your Google account from the emulator (Settings > Passwords & accounts) after WhatsApp is installed.
- The emulator uses 3 GB of RAM next to Docker and Ollama. If the laptop struggles, close other apps.

## If something goes wrong

| Symptom | Fix |
|---|---|
| `demo.bat emulator` says acceleration is unavailable, or the phone is extremely slow | Windows search for "Turn Windows features on or off", tick **Windows Hypervisor Platform**, restart. |
| The phone window is too big, or partly off the screen | Run `demo.bat emulator -FitOnly`. It resizes the window to fit your main screen and centres it. This also happens automatically on every start. |
| The picture freezes or glitches (the clock stops moving) | Close it and run `demo.bat emulator -ColdBoot`. The launcher already uses the stable `angle_indirect` graphics mode; if it still freezes, add `-Gpu swiftshader_indirect` (slower, always works). Closing other heavy apps helps too. |
| A message sits on the clock icon and never sends (WhatsApp is not connecting) | Run `demo.bat emulator -Reconnect` (toggles airplane mode) and wait about 30 seconds. This fixed it during setup. |
| The phone shows a black screen or never finishes booting | Wait up to 5 minutes the first time. Otherwise close it and run `demo.bat emulator -Wipe` (this logs WhatsApp out). |
| WhatsApp never gets the code | Ask for the voice call option. Check the spare number has signal and the right country code. |
| WhatsApp says it can't run on this device | See the fallback above (register on a real phone, then link the emulator). |
| The bot does not reply | `demo.bat check`. Re-send the `join` code. Check the ngrok inspector at `http://127.0.0.1:4040`. |
| The owner alert does not show up | It goes to your main number, not the emulator. Check that phone has joined the sandbox (send the `join` code again), or approve from the dashboard. |
