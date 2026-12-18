# Demo video generator

`docs/BakeriQ-demo.mp4` is a narrated 1080p walkthrough (about 3 min 17 s). It is built from:

- slides from the deck (intro and go-live),
- the live app on the local demo stack (registration form, approvals, cart, orders, billing, invoice),
- the WhatsApp conversation animated from the bot's real message log (text, buttons and times as sent),
- a Windows text-to-speech voice (Microsoft Zira) for the narration.

Real phone numbers are masked while recording: set `DEMO_MASK_MAP` (JSON list of `[real, fake]` pairs, e.g. `[["+91XXXXXXXXXX","+919876500000"]]`) before running the recorder. Include each number in both its compact and spaced forms if the app shows both.

## Rebuild

1. Start the stack: `demo.bat` (repo root).
2. Install the recorder dependency once: `npm install playwright-core` in a scratch folder.
3. Create throwaway demo data (prints a JSON line starting with `DEMO:`):
   `docker compose exec -T -e PYTHONPATH=/app api python - < docs/video-src/prep-demo-data.py`
4. Put the slide images the recorder uses (Slide1.PNG, Slide3.PNG, Slide7.PNG, s18.png: exports of deck slides 1, 3, 7 and 18) in a folder and record:
   `set SLIDES_DIR=<that folder>`
   `set NODE_PATH=<scratch folder>\node_modules`
   `node docs\video-src\record-demo.js <work folder> docs\BakeriQ-demo.mp4 --demo "<the JSON from step 3>"`
   Use `--only s05,s09` to re-record some scenes; the final file is re-joined from all finished scenes.
5. Clean up: `docker compose exec -T -e PYTHONPATH=/app api python - < docs/video-src/cleanup-demo-data.py`

<!-- coderabbit-ai-generated:v1 -->

<!-- coderabbit-ai-generated-section:v1:323842674677cae5dcc30e1e8881c2ff07c1d37075701fb54868c6b357b9c98a -->

The recorder uses `BAKERIQ_OWNER_PASSWORD` from its environment to sign in as the seeded owner. Supply the password chosen during seeding through your local secret configuration.

Needs Google Chrome, ffmpeg and ffprobe on PATH. Cart links last 30 minutes, so do steps 3 and 4 together.

<!-- /coderabbit-ai-generated:v1 -->
Nothing in this process sends a WhatsApp message.
