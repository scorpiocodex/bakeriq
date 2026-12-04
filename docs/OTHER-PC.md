# Running the demo on a PC that is not yours

`demo.bat` checks the PC first. Anything missing is listed and, after you type `YES`, restored from the USB
bundle or downloaded and installed.

## What the other PC needs

Check these before relying on it, ideally by asking the host in advance.

| Need | Why |
|---|---|
| Windows 10 or 11, 64-bit Intel/AMD | The phone image and tools are built for it. |
| **Administrator rights**, if Docker Desktop is not already installed | Installing Docker, WSL 2 or the hypervisor feature needs them. |
| Virtualization switched on in the BIOS | Docker and the phone cannot run without it. No script can change this. |
| One or two **restarts**, if Docker or the hypervisor feature is missing | Run `demo.bat` again after each; it carries on. |
| About 40 GB free (13 GB for the copied folder, the rest for setup) and 16 GB RAM | 8 GB works only without the phone (`demo.bat -NoEmulator`, use your real phone). |
| Internet that allows Twilio, ngrok and WhatsApp | Needed for the demo itself, bundle or not. |

A locked-down company PC may refuse the installs. Ask for 30 to 60 minutes of preparation time, and keep the
video (`docs\BakeriQ-demo.mp4`) and the deck as the fallback.

## Before you leave (on your laptop)

1. `demo.bat`, then `demo.bat reset` so the copy of the database starts with a brand-new buyer.
2. `demo.bat pack` (type `YES`). It fills `portable\` (about 13 GB). Repeat it whenever the project or the phone changes.
3. `demo.bat stop`.
4. Copy the **whole project folder** to a USB stick formatted **exFAT or NTFS**. FAT32 cannot hold the big files.
   A `git clone` is not enough: it has neither your `.env` files nor `portable\`.

## The demo phone exists twice

`pack` copies the emulator **including its WhatsApp registration**. WhatsApp expects one device per number.

- Never have both copies running. Run `demo.bat stop` on the laptop before starting the other PC.
- After a demo elsewhere, WhatsApp on one copy may sign out or show "Waiting for this message". Fixing that needs a
  new SMS code, so keep the spare SIM reachable.

## On the other PC

1. Copy the folder from the stick to the local disk, for example `C:\bakeriq`. Do not run it from the stick.
2. Make sure your laptop's demo is stopped: ngrok's free plan allows one tunnel at a time, and the same WhatsApp
   login must not run on two phones at once.
3. Double-click `demo.bat`. If it lists missing items, read them and type `YES`.
4. If it says to restart, restart and double-click `demo.bat` again. If a Docker Desktop window asks you to accept
   terms or update WSL, do that first.
5. Wait for "All set". In the phone: open the Twilio chat, send your `join <two-words>` code if more than 2 days
   have passed, then `Hi`. If a message stays on a clock icon, run `demo.bat emulator -Reconnect` and wait a minute.

## Afterwards (on the other PC)

    demo.bat cleanup

Type the confirmation it asks for. It removes the containers, database and project images, the phone, AI model and
Android SDK that setup put there, and your `.env` files and `portable\`. Then delete the folder. It does **not**
uninstall Docker Desktop, Ollama or Java, remove the downloaded database and Redis base images, or switch Windows
features back off. It refuses to run on the laptop that packed the bundle.

If it says nothing shows the PC is borrowed (you copied an unpacked folder to a PC that already had everything),
use `demo.bat cleanup -Force`.

## The USB stick holds your keys and logins

`.env` (Twilio), `portable\ngrok\` (ngrok authtoken) and `portable\avd\` (your WhatsApp login and the Google
account on the emulator) are all usable by whoever has the files. They are git-ignored and not encrypted.
Consider an encrypted stick. If it is lost: rotate the Twilio auth token and the ngrok authtoken, change the Google
account password and sign out its devices, and re-register WhatsApp for the demo number.

## Without the bundle

If you copy the folder without running `pack`, setup downloads Docker Desktop, ngrok, Ollama and the model, Java and
the Android emulator (several GB; allow an hour) and asks for your ngrok authtoken. The phone it creates is
**empty**: WhatsApp has to be installed and registered by hand with an SMS code (`EMULATOR-DEMO.md`). Pack first.

## What has been tested

Tested on the packing laptop:

- Restoring the phone, Android SDK and AI model from the bundle into empty folders; the copied phone booted from
  there with WhatsApp still signed in.
- Setting up an empty database, both from the packed copy and from scratch (in throwaway databases).
- Starting from a stopped Docker Desktop, the tunnel with the packed ngrok config, and the normal full start.
- The missing-item list (simulated), cancelling it, and cleanup's refusals and dry run.

**Not** tested, because it needs a second, clean PC: installing Docker Desktop, WSL, Ollama and Java, restarting,
switching on the hypervisor, downloading the Android emulator and creating a new phone, loading the packed Docker
images, and cleanup actually deleting. Try it once on any spare PC before you depend on it.
