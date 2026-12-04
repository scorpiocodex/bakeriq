# Windows demo launcher: one file

Everything is `demo.bat` in the repo root. Double-click it to start the whole demo.

| Command | What it does |
|---|---|
| `demo.bat` | First checks that this PC has what the demo needs and offers to install anything missing. Then starts Docker Desktop if needed, runs `docker compose up -d`, makes sure Ollama is running, starts the ngrok tunnel (endpoint `bakeriq-api` from your `ngrok.yml`), starts the Android phone emulator, then runs the readiness check. |
| `demo.bat setup` | Only the check and install step. `-DryRun` just lists what is missing. |
| `demo.bat pack` | On your own laptop: bundles the phone (with its logins), Android SDK, AI model, Docker images, database copy and ngrok config into `portable\` for a USB stick. |
| `demo.bat cleanup` | On a borrowed PC afterwards: removes your keys, logins and data. `-DryRun` just lists. Refuses on the packing laptop. |
| `demo.bat stop` | Closes the tunnel, stops the containers and shuts the phone down. Data and the phone's WhatsApp login are kept. |
| `demo.bat check` | Read-only readiness check: stack, tunnel, Ollama, Twilio account, whether Twilio has recently reached the bot, the emulator, and what BakeriQ knows about the demo phone. Sends nothing. |
| `demo.bat customer -Phone +91...` | Remembers the demo **customer's** number (the emulator's WhatsApp). `check` and `reset` use it. Stored in `demo.local.json` in the project folder (git-ignored), so it travels with a copy. Your main number stays the owner. |
| `demo.bat reset` | Optional. Shows what BakeriQ holds for the demo customer and, after you type YES, deletes only that number's customer, orders, chat log and registrations so onboarding can be replayed. |
| `demo.bat phone` | Rarely needed: changes which number receives **owner** alerts (default: your main number from `.env`). Restarts the bot. |
| `demo.bat emulator` | Just the phone emulator. Add `-Stop`, `-FitOnly` (re-fit the window), `-ColdBoot` (boot from scratch if the picture freezes), `-Reconnect` (fix messages stuck on a clock icon) or `-Wipe` (factory-fresh phone). |
| `demo.bat help` | Lists all of this. |

Options for the start: `-NoEmulator` (saves about 3 GB of memory), `-NoBrowser`, `-Rebuild`, `-ColdBoot`.

Safe to run repeatedly: anything already running is reused. A database that already has tables is never reset;
only an empty one (a new PC) is filled, from the packed copy or with sample data.

Demoing on someone else's PC: see `docs/OTHER-PC.md`.

Twilio sandbox, once per demo: set "When a message comes in" to `<ngrok url>/api/v1/webhooks/twilio` (the start prints it and copies it to the clipboard), make sure the demo phone has joined the sandbox in the last 72 hours, then message the sandbox number.

The step-by-step demo script is `docs/MOBILE-DEMO.md`; the phone emulator guide is `docs/EMULATOR-DEMO.md`. The scripts behind this launcher are in this folder.
