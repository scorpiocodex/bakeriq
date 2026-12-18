// Records the BakeriQ narrated demo video.
//
//   node record-demo.js <workDir> <out.mp4> [--only sceneId,sceneId] [--demo '<json from prep-demo-data.py>']
//
// Needs: playwright-core (npm), Google Chrome, ffmpeg/ffprobe on PATH, Windows (for the TTS voice),
// and the demo stack running (start-demo.bat). Each scene is captured frame by frame through the
// Chrome DevTools screencast (JPEG, near-lossless), so no screen is taken over and nothing is
// re-encoded twice. Narration is generated with the Windows "Zira" voice.
const fs = require("fs");
const path = require("path");
const cp = require("child_process");
const { chromium } = require("playwright-core");

const args = process.argv.slice(2);
const WORK = path.resolve(args[0]);
const OUT = path.resolve(args[1]);
const flag = (n) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : null; };
const ONLY = flag("--only") ? flag("--only").split(",") : null;
const DEMO = JSON.parse(flag("--demo"));
const CHROME = "C:/Program Files/Google/Chrome/Application/chrome.exe";
const SRC = __dirname.replace(/\\/g, "/");
const SHOTS = path.resolve(SRC, "../screenshots").replace(/\\/g, "/") + "/";
const SLIDES = process.env.SLIDES_DIR.replace(/\\/g, "/") + "/"; // folder with Slide1.PNG, Slide3.PNG, Slide7.PNG, s18.png
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const run = (cmd, a) => cp.execFileSync(cmd, a, { stdio: ["ignore", "pipe", "pipe"] }).toString();

let STATE; // browser storage with the owner signed in
const COLORS = { owner: "#2563EB", wa: "#16A34A", web: "#B8440F" };
const LEAD = 0.3, TAIL = 0.7; // seconds of picture before the voice starts / after it ends

// ------------------------------------------------------------------ scenes
const scenes = [
  { id: "s01", kind: "image", img: SLIDES + "Slide1.PNG", text:
    "This is BakeriQ: a WhatsApp-first order management system for a vendor bakery that sells to other bakeries. In the next few minutes, we will follow one order from a WhatsApp message all the way to an invoice." },
  { id: "s02", kind: "image", img: SLIDES + "Slide3.PNG", text:
    "The problem is simple. Orders arrive as informal WhatsApp messages, regular buyers just say the usual, and nothing is written down until billing time. BakeriQ adds a thin layer of structure, without moving buyers off WhatsApp." },
  { id: "s03", kind: "image", img: SLIDES + "Slide7.PNG", text:
    "Here is how it works. The buyer messages the bakery on WhatsApp. Twilio forwards the message to the BakeriQ backend. When the message is free text, a local Llama model reads it into items and quantities, and a menu matcher checks them against the real catalogue. The buyer gets a one-tap link to a pre-filled cart, and the owner sees everything on a live dashboard." },
  { id: "s04", kind: "chat", ch: "wa", tag: "STEP 2 · ONBOARD A BUYER", title: "A new number says hi", chat: "chat1-register", text:
    "Let's start with a brand new buyer. They say hi to the bakery's WhatsApp number, and the bot replies with a Register now button." },
  { id: "s05", kind: "phone", ch: "web", tag: "STEP 2 · ONBOARD A BUYER", title: "The registration form", src: () => `http://localhost:8000/web/register/${DEMO.register}`,
    text: "The button opens a registration form. The phone number comes from WhatsApp and is locked, so nobody can register someone else's number. The buyer enters a name and a delivery address.",
    async act(page, f, T, at) {
      const type = async (ph, v, t) => { await at(t); await f.getByPlaceholder(ph).first().focus(); await f.getByPlaceholder(ph).first().pressSequentially(v, { delay: 70 }); };
      await type("e.g. Anita Kumar", "Demo Customer", 2.0);
      await type("e.g. 12 MG Road", "12 MG Road", 4.2);
      await type("e.g. Near Kadavanthra Junction", "Near Demo Junction", 6.0);
      await type("Kochi", "Kochi", 8.4);
      await type("682020", "682020", 9.6);
      await at(T - 2.4); await f.getByRole("button", { name: /submit registration/i }).focus();
    } },
  { id: "s06", kind: "desktop", ch: "owner", tag: "STEP 2 · ONBOARD A BUYER", title: "Approve the new buyer", url: "localhost:5173/app/approvals", src: () => "http://localhost:5173/app/approvals",
    text: "The owner is alerted on WhatsApp, and the new buyer appears in the approvals queue on the dashboard, with the name, phone number and address. One tap on Approve makes them a customer, and the bot tells them they are approved.",
    async act(page, f, T, at) {
      await at(2.5); await f.getByRole("button", { name: "Approve" }).focus();
    } },
  { id: "s07", kind: "chat", ch: "wa", tag: "STEP 3 · ORDER", title: "Greeting and menu", chat: "chat3-greeting-menu", text:
    "Now the buyer can order. Saying hi brings a personal greeting with buttons, and Menu lists today's items with their prices." },
  { id: "s08", kind: "chat", ch: "wa", tag: "STEP 3 · ORDER", title: "A free-text order", chat: "chat4-freetext-order", text:
    "Buyers can also just type. Two veg puff and three ladoo, please. That matches no keyword, so the local language model reads it into items and quantities, the matcher confirms them against the real menu, and the bot replies with what it understood and a link to the cart." },
  { id: "s09", kind: "phone", ch: "web", tag: "STEP 3 · ORDER", title: "The cart opens pre-filled", src: () => `http://localhost:8000/web/new/${DEMO.cart}`,
    text: "The link opens the customer web app with the cart already filled in. No login and no app to install. The buyer can change quantities, add items from the menu, and then confirm.",
    async act(page, f, T, at) {
      await at(3.0); await f.getByRole("button", { name: /add more items/i }).evaluate((e) => e.click());
      await at(6.0); await page.mouse.move(430, 600); await page.mouse.wheel(0, 260);
      await at(9.5); await page.mouse.wheel(0, -260);
      await at(T - 1.5); await f.getByRole("button", { name: /confirm & place order/i }).focus();
    } },
  { id: "s10", kind: "chat", ch: "wa", tag: "STEP 3 · ORDER", title: "Confirmation, status and invoice", chat: "chat5-confirm-status-invoice", text:
    "Once the order is placed, the bot sends a confirmation card. The buyer can check the status, or tap Invoice to get a link to the invoice." },
  { id: "s11", kind: "desktop", ch: "owner", tag: "STEP 4 · FULFIL", title: "The owner sees the order", url: "localhost:5173/app/orders", src: () => "http://localhost:5173/app/orders",
    text: "On the owner's side, the order appears on the dashboard straight away. Click it to see the items and notes, and the status, which moves from received to preparing, ready and delivering.",
    async act(page, f, T, at) {
      await at(2.5); await f.locator("tbody tr").first().evaluate((e) => e.click());
    } },
  { id: "s12", kind: "desktop", ch: "owner", tag: "STEP 5 · BILL", title: "Billing", url: "localhost:5173/app/billing", src: () => "http://localhost:5173/app/billing",
    text: "Billing is organised per customer, per day. The owner picks a date range, sees revenue and order counts, and opens any customer's invoices.",
    async act(page, f, T, at) {
      await at(3.0); await f.getByText("Anita Menon").first().evaluate((e) => e.click());
      await at(6.5); await f.goto("http://localhost:5173/app/billing/b71c1f38-d474-4cc8-a60e-ca92cf9a1944/invoice/2026-11-22").catch(() => {});
    } },
  { id: "s13", kind: "phone", ch: "web", tag: "STEP 5 · BILL", title: "The invoice on the phone", src: () => `http://localhost:8000/web/invoice/${DEMO.invoice}`,
    text: "And the buyer's invoice opens right in the phone browser, from the WhatsApp button, with no login.",
    async act(page, f, T, at) { await at(2.0); await page.mouse.move(430, 600); await page.mouse.wheel(0, 200); } },
  { id: "s14", kind: "image", img: SLIDES + "s18.png", text:
    "BakeriQ already works end to end. What is left to go live is mostly deployment: hosting and a permanent address, a production WhatsApp sender, real accounts and secrets, and CI with backups and monitoring. That is BakeriQ." },
];

// ------------------------------------------------------------------ wrapper pages
const CSS = `*{box-sizing:border-box}body{margin:0;width:1920px;height:1080px;background:#fff;font-family:Calibri,'Segoe UI',sans-serif;color:#2B1A12;overflow:hidden;position:relative}
.tag{font-size:26px;letter-spacing:3px;font-weight:700}.title{font-family:Cambria,Georgia,serif;font-size:68px;font-weight:700;line-height:1.1;margin:14px 0 28px}
.cap{font-size:34px;line-height:1.42;color:#6B4A38}.note{position:absolute;font-size:22px;font-style:italic;color:#8A6F5E}
.phone{position:absolute;left:190px;top:50px;width:473px;height:981px;background:#17171b;border-radius:62px;box-shadow:0 18px 50px rgba(60,35,20,.35)}
.screen{position:absolute;left:18px;top:18px;width:437px;height:945px;border-radius:46px;overflow:hidden;background:#fff}
.screen iframe{border:0;width:390px;height:844px;transform:scale(1.1205);transform-origin:0 0}
.browser{position:absolute;left:44px;top:70px;width:1230px;height:900px;border-radius:16px;background:#fff;box-shadow:0 16px 46px rgba(60,35,20,.30);overflow:hidden;border:1px solid #E5DED8}
.bar{height:44px;background:#F3F0ED;display:flex;align-items:center;gap:8px;padding:0 16px;font-size:20px;color:#6B4A38}
.dot{width:13px;height:13px;border-radius:50%;background:#D9CFC8}.urlbox{margin-left:14px;background:#fff;border-radius:8px;padding:4px 16px;flex:1}
.browser iframe{border:0;width:1280px;height:890px;transform:scale(.9609);transform-origin:0 0;margin-top:0}
.fade{animation:zoom 60s linear forwards}@keyframes zoom{from{transform:scale(1)}to{transform:scale(1.06)}}`;

function wrapperHtml(s) {
  const tag = `<div class="tag" style="color:${COLORS[s.ch] || "#8A6F5E"}">${s.tag || ""}</div>`;
  if (s.kind === "image") return `<!doctype html><meta charset=utf-8><style>${CSS}</style><body style="background:#000"><img class="fade" src="file:///${s.img}" style="width:1920px;height:1080px;transform-origin:50% 50%"></body>`;
  if (s.kind === "chat") return `<!doctype html><meta charset=utf-8><style>${CSS}</style><body>
<div class="phone"><div class="screen"><iframe id="app" src="file:///${SHOTS}chat-src/${s.chat}.html"></iframe></div></div>
<div style="position:absolute;left:800px;top:250px;width:1030px">${tag}<div class="title">${s.title}</div><div class="cap">${s.text}</div></div>
<div class="note" style="left:800px;bottom:56px">Chat re-created from the bot's real message log (text, buttons and times as sent).</div></body>`;
  if (s.kind === "phone") return `<!doctype html><meta charset=utf-8><style>${CSS}</style><body>
<div class="phone"><div class="screen"><iframe id="app" src="${s.src()}"></iframe></div></div>
<div style="position:absolute;left:800px;top:250px;width:1030px">${tag}<div class="title">${s.title}</div><div class="cap">${s.text}</div></div>
<div class="note" style="left:800px;bottom:56px">Live app running on the local demo stack.</div></body>`;
  return `<!doctype html><meta charset=utf-8><style>${CSS}</style><body>
<div class="browser"><div class="bar"><span class="dot"></span><span class="dot"></span><span class="dot"></span><span class="urlbox">${s.url}</span></div><iframe id="app" src="${s.src()}"></iframe></div>
<div style="position:absolute;left:1316px;top:96px;width:560px">${tag}<div class="title" style="font-size:54px">${s.title}</div><div class="cap" style="font-size:30px">${s.text}</div></div>
<div class="note" style="left:1316px;bottom:56px;width:540px">Live app running on the local demo stack.</div></body>`;
}

// Real number -> fake number pairs to hide in every scene, e.g. DEMO_MASK_MAP='[["+91XXXXXXXXXX","+919876500000"]]'.
// The default is empty so no real number is stored in this file.
const MAP = JSON.parse(process.env.DEMO_MASK_MAP || "[]");
const MASK = `(() => { const map=${JSON.stringify(MAP)};
 const fix=n=>{ if(n.nodeType===3){ let v=n.nodeValue; for(const [a,b] of map) if(v.includes(a)) v=v.split(a).join(b); if(v!==n.nodeValue) n.nodeValue=v; } else if(n.childNodes) n.childNodes.forEach(fix); };
 const start=()=>{ fix(document); new MutationObserver(ms=>ms.forEach(m=>{ m.addedNodes.forEach(fix); if(m.type==='characterData') fix(m.target); })).observe(document,{childList:true,subtree:true,characterData:true}); };
 if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',start); else start(); })();`;

// ------------------------------------------------------------------ audio
function makeNarration(list) {
  fs.mkdirSync(path.join(WORK, "audio"), { recursive: true });
  const json = path.join(WORK, "narration.json");
  fs.writeFileSync(json, JSON.stringify(list.map((s) => ({ id: s.id, text: s.text }))), "utf8");
  run("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", path.join(__dirname, "tts.ps1"), "-Json", json, "-OutDir", path.join(WORK, "audio")]);
  for (const s of list) {
    const f = path.join(WORK, "audio", s.id + ".wav");
    s.D = parseFloat(run("ffprobe", ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f]));
  }
}

// ------------------------------------------------------------------ recording
async function recordScene(browser, s) {
  const T = LEAD + s.D + TAIL;
  const dir = path.join(WORK, "frames", s.id);
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const wfile = path.join(WORK, "wrappers", s.id + ".html");
  fs.mkdirSync(path.dirname(wfile), { recursive: true });
  fs.writeFileSync(wfile, wrapperHtml(s), "utf8");

  const ctx = await browser.newContext({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1, storageState: STATE });
  await ctx.addInitScript(MASK);
  if (s.id === "s05" && MAP.length) {
    // The read-only input is populated from this response, not a DOM text node.
    // Mask every fetch before React sees it, including refetches during capture.
    const registrationUrl = new URL(`/api/v1/register/${DEMO.register}`, s.src()).href;
    await ctx.route(registrationUrl, async (route) => {
      if (route.request().method() !== "GET") return route.continue();
      try {
        const response = await route.fetch();
        if (response.status() !== 200) return await route.fulfill({ response });
        const data = await response.json();
        const pair = MAP.find(([real]) => real === data.phone);
        if (!pair) return await route.fulfill({ response });
        const headers = response.headers();
        delete headers["content-length"];
        delete headers["content-encoding"];
        await route.fulfill({ response, headers, json: { ...data, phone: pair[1] } });
      } catch {
        // Never retry the request without masking if interception fails.
        await route.abort();
      }
    });
  }
  const page = await ctx.newPage();
  await page.goto("file:///" + wfile.replace(/\\/g, "/"), { waitUntil: "load" });
  let frame = page.frames().find((f) => f !== page.mainFrame());
  if (frame) await frame.waitForLoadState("load").catch(() => {});
  await page.evaluate(() => document.fonts && document.fonts.ready);
  if (s.kind === "chat") {
    await frame.evaluate(() => document.querySelectorAll(".row").forEach((r) => { r.style.opacity = 0; r.style.transform = "translateY(12px)"; r.style.transition = "opacity .45s, transform .45s"; }));
  }
  if (s.kind === "desktop" || s.kind === "phone") await sleep(1800); // let the app render before the clock starts

  const frames = [];
  const cdp = await ctx.newCDPSession(page);
  let n = 0;
  cdp.on("Page.screencastFrame", (ev) => {
    const f = path.join(dir, String(++n).padStart(5, "0") + ".jpg");
    fs.writeFileSync(f, Buffer.from(ev.data, "base64"));
    frames.push({ f, ts: ev.metadata.timestamp });
    cdp.send("Page.screencastFrameAck", { sessionId: ev.sessionId }).catch(() => {});
  });
  const t0ms = Date.now();
  const first = path.join(dir, "00000.jpg");
  await page.screenshot({ path: first, type: "jpeg", quality: 92 });
  frames.push({ f: first, ts: t0ms / 1000 });
  await cdp.send("Page.startScreencast", { format: "jpeg", quality: 92, maxWidth: 1920, maxHeight: 1080, everyNthFrame: 1 });

  const at = async (sec) => { const w = t0ms + sec * 1000 - Date.now(); if (w > 0) await sleep(w); };
  if (s.kind === "chat") {
    const rows = await frame.evaluate(() => document.querySelectorAll(".row").length);
    const span = Math.max(1, s.D - 2.2);
    for (let i = 0; i < rows; i++) {
      await at(LEAD + 0.5 + (span * i) / rows);
      await frame.evaluate((k) => { const r = document.querySelectorAll(".row")[k]; r.style.opacity = 1; r.style.transform = "none"; }, i);
    }
  } else if (s.act) {
    await s.act(page, frame, T, async (sec) => at(LEAD + sec));
  }
  await at(T);
  await cdp.send("Page.stopScreencast").catch(() => {});
  await sleep(150);
  await ctx.close();

  // frame list with real durations
  frames.sort((a, b) => a.ts - b.ts);
  const endTs = t0ms / 1000 + T;
  let list = "ffconcat version 1.0\n";
  frames.forEach((fr, i) => {
    const next = i + 1 < frames.length ? frames[i + 1].ts : endTs;
    const d = Math.max(0.001, Math.min(next - fr.ts, endTs - fr.ts));
    list += `file '${fr.f.replace(/\\/g, "/")}'\nduration ${d.toFixed(4)}\n`;
  });
  list += `file '${frames[frames.length - 1].f.replace(/\\/g, "/")}'\n`;
  const listFile = path.join(dir, "list.txt");
  fs.writeFileSync(listFile, list);

  const out = path.join(WORK, "scenes", s.id + ".mp4");
  fs.mkdirSync(path.dirname(out), { recursive: true });
  run("ffmpeg", ["-y", "-f", "concat", "-safe", "0", "-i", listFile, "-i", path.join(WORK, "audio", s.id + ".wav"),
    "-filter_complex", `[0:v]fps=30,scale=1920:1080:flags=lanczos,format=yuv420p,fade=t=in:st=0:d=0.25,fade=t=out:st=${(T - 0.25).toFixed(2)}:d=0.25[v];` +
      `[1:a]aresample=44100,adelay=${Math.round(LEAD * 1000)}|${Math.round(LEAD * 1000)},apad,atrim=0:${T.toFixed(3)},afade=t=in:st=0:d=0.05,afade=t=out:st=${(T - 0.2).toFixed(2)}:d=0.2[a]`,
    "-map", "[v]", "-map", "[a]", "-t", T.toFixed(3), "-c:v", "libx264", "-crf", "17", "-preset", "medium", "-c:a", "aac", "-b:a", "160k", out]);
  console.log(`scene ${s.id}: ${T.toFixed(1)}s, ${frames.length} frames`);
}

(async () => {
  fs.mkdirSync(WORK, { recursive: true });
  const todo = scenes.filter((s) => !ONLY || ONLY.includes(s.id));
  makeNarration(todo);
  const browser = await chromium.launch({ executablePath: CHROME, headless: true, args: ["--disable-features=ThirdPartyStoragePartitioning"] });
  // owner login: the dashboard keeps its token in localStorage; sign in once and reuse it
  const login = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const lp = await login.newPage();
  await lp.goto("http://localhost:5173/app/login");
  await lp.getByRole("textbox", { name: /email/i }).fill("owner@bakeriq.com");
  const password = process.env.BAKERIQ_OWNER_PASSWORD;
  if (!password) throw new Error("Set BAKERIQ_OWNER_PASSWORD for the demo recorder.");
  await lp.getByRole("textbox", { name: /password/i }).fill(password);
  await lp.getByRole("button", { name: /sign in/i }).click();
  await lp.waitForURL((u) => !u.pathname.endsWith("/login"), { timeout: 15000 });
  STATE = await login.storageState();
  await login.close();
  for (const s of todo) await recordScene(browser, s);
  await browser.close();

  const all = scenes.filter((s) => fs.existsSync(path.join(WORK, "scenes", s.id + ".mp4")));
  const listFile = path.join(WORK, "concat.txt");
  fs.writeFileSync(listFile, all.map((s) => `file '${path.join(WORK, "scenes", s.id + ".mp4").replace(/\\/g, "/")}'`).join("\n"));
  run("ffmpeg", ["-y", "-f", "concat", "-safe", "0", "-i", listFile, "-c", "copy", "-movflags", "+faststart", OUT]);
  const dur = run("ffprobe", ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", OUT]).trim();
  console.log(`wrote ${OUT} (${all.length} scenes, ${parseFloat(dur).toFixed(1)}s)`);
})();
