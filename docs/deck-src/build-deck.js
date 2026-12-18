// BakeriQ deck generator.
// Run: NODE_PATH=<folder with node_modules> node build-deck.js <out.pptx>
// Needs: pptxgenjs, and the pptx skill's apply_theme.js (path below).
const pptxgen = require("pptxgenjs");
const { applyTheme } = require("C:/Users/scorp/.claude/skills/synced/7c6b6bbf-51c5-448c-a471-02d7e75ffd79_97990abf-d2f4-471a-8e27-a4afeff12c16/pptx/scripts/apply_theme.js");

const SHOTS = require("path").join(__dirname, "../screenshots/").replace(/\\/g, "/");
const OUT = process.argv[2];

const THEME = {
  name: "BakeriQ",
  headFontFace: "Cambria",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "2B1A12", lt1: "FFFFFF", dk2: "6B4A38", lt2: "F3F0ED",
    accent1: "DD6012", accent2: "B8440F", accent3: "2563EB",
    accent4: "16A34A", accent5: "8A6F5E", accent6: "F2B84B",
    hlink: "2563EB", folHlink: "6B4A38",
  },
};

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.33 x 7.5
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "BakeriQ: from WhatsApp order to invoice";
const C = pres.SchemeColor;

const FOOT = { text: { text: "BakeriQ \u00B7 from WhatsApp order to invoice", options: { x: 0.5, y: 7.0, w: 6, h: 0.3, fontSize: 10, color: C.accent5, margin: 0, isTextBox: true } } };
const NUM = { x: 12.3, y: 7.0, w: 0.6, h: 0.3, fontSize: 10, color: C.accent5, align: "right" };

pres.defineSlideMaster({
  title: "CONTENT", background: { color: "FFFFFF" }, slideNumber: NUM,
  objects: [FOOT, { placeholder: { options: { name: "title", type: "title", x: 8.3, y: 1.15, w: 4.5, h: 1.1, fontFace: "Cambria", fontSize: 28, bold: true, color: C.text1, valign: "top", align: "left", margin: 0 }, text: "" } }],
});
pres.defineSlideMaster({
  title: "WIDE", background: { color: "FFFFFF" }, slideNumber: NUM,
  objects: [FOOT, { placeholder: { options: { name: "title", type: "title", x: 0.5, y: 0.5, w: 12.3, h: 0.8, fontFace: "Cambria", fontSize: 34, bold: true, color: C.text1, valign: "top", align: "left", margin: 0 }, text: "" } }],
});
pres.defineSlideMaster({
  title: "DARK", background: { color: "2B1A12" },
  objects: [{ placeholder: { options: { name: "title", type: "title", x: 0.9, y: 2.3, w: 11.5, h: 1.3, fontFace: "Cambria", fontSize: 54, bold: true, color: C.background1, valign: "top", align: "left", margin: 0 }, text: "" } }],
});

const DESK = { w: 2880, h: 1800 };
const MOB = { w: 780, h: 1688 };

function addShot(slide, file, kind, alt) {
  const zone = { x: 0.5, y: 0.6, w: 7.4, h: 6.2 };
  const px = kind === "mobile" ? MOB : DESK;
  const pad = 0.12;
  const maxW = zone.w - 2 * pad, maxH = zone.h - 2 * pad;
  let w = maxW, h = (w * px.h) / px.w;
  if (h > maxH) { h = maxH; w = (h * px.w) / px.h; }
  const fw = w + 2 * pad, fh = h + 2 * pad;
  const fx = zone.x + (zone.w - fw) / 2, fy = zone.y + (zone.h - fh) / 2;
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, {
    x: fx, y: fy, w: fw, h: fh, rectRadius: 0.08,
    fill: { color: C.background1 }, line: { color: C.background2, width: 1 },
    shadow: { type: "outer", color: "6B4A38", opacity: 0.22, blur: 10, offset: 3, angle: 90 },
    objectName: "Screenshot frame",
  });
  slide.addImage({ path: SHOTS + file, x: fx + pad, y: fy + pad, w, h, altText: alt, objectName: "Screenshot" });
}

const CH = {
  owner: { label: "OWNER DASHBOARD", color: C.accent3 },
  wa: { label: "WHATSAPP", color: C.accent4 },
  web: { label: "CUSTOMER WEB APP", color: C.accent2 },
};
const LOGCAP = "Rendered from the bot's real message log and Twilio records: text, buttons and times are as sent. Not a phone screenshot.";

const STEPS = {
  1: "STEP 1 \u00B7 SET UP", 2: "STEP 2 \u00B7 ONBOARD A BUYER", 3: "STEP 3 \u00B7 ORDER", 4: "STEP 4 \u00B7 FULFIL", 5: "STEP 5 \u00B7 BILL",
};

function flowSlide(d, section, appendix) {
  const s = pres.addSlide({ masterName: "CONTENT", sectionTitle: section });
  s.addText(d.title, { placeholder: "title" });
  addShot(s, d.file, d.kind, d.title);
  const tag = (appendix ? "APPENDIX \u00B7 " : "") + STEPS[d.step];
  s.addText([
    { text: tag, options: { fontSize: 11, color: C.accent5, breakLine: true } },
    { text: CH[d.ch].label, options: { fontSize: 12, bold: true, charSpacing: 2, color: CH[d.ch].color } },
  ], { x: 8.3, y: 0.5, w: 4.5, h: 0.55, margin: 0, valign: "top", isTextBox: true, objectName: "Step and channel tag" });
  const runs = d.bullets.map((b, i) => ({ text: b, options: { bullet: { indent: 16 }, breakLine: i < d.bullets.length - 1, paraSpaceAfter: 9 } }));
  s.addText(runs, { x: 8.3, y: 2.4, w: 4.5, h: 3.6, fontSize: 15, color: C.text1, valign: "top", margin: 0, isTextBox: true, objectName: "Description" });
  if (d.caption) s.addText(d.caption, { x: 8.3, y: 6.05, w: 4.5, h: 0.75, fontSize: 12, italic: true, color: C.accent5, valign: "top", margin: 0, isTextBox: true, objectName: "Caption" });
}

function card(s, x, y, w, h, fillColor) {
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.1, fill: { color: fillColor || C.background2 }, line: { color: fillColor || C.background2, width: 0 }, objectName: "Card" });
}
function badge(s, x, y, label, color, size) {
  const d = size || 0.6;
  s.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color }, line: { color, width: 0 }, objectName: "Badge " + label });
  s.addText(String(label), { x, y, w: d, h: d, fontSize: d >= 0.6 ? 20 : 16, bold: true, color: C.background1, align: "center", valign: "middle", margin: 0, isTextBox: true });
}
function wideTitle(s, title, sub) {
  s.addText(title, { placeholder: "title" });
  if (sub) s.addText(sub, { x: 0.5, y: 1.35, w: 12.3, h: 0.5, fontSize: 16, color: C.text2, margin: 0, isTextBox: true });
}

// ---------------------------------------------------------------- slide data
const D = {
  // happy path (core)
  hi: { step: 2, ch: "wa", title: "A new number says hi", file: "30-chat1-register.png", kind: "mobile", caption: LOGCAP, bullets: [
    "Someone the vendor does not know messages the WhatsApp number.",
    "The bot replies with a one-tap card: \"Register now\" opens the registration form.",
    "Tappable buttons are WhatsApp Content Templates; the link carries a one-time token."] },
  form: { step: 2, ch: "web", title: "Registration form, filled in", file: "20-whatsapp-register-filled.png", kind: "mobile", caption: "Placeholder details and a fake demo number were used.", bullets: [
    "The one-time link is valid for 12 hours, and the phone number is locked to the sender.",
    "The buyer enters a name and a full delivery address.",
    "Submitting shows \"Registration submitted\" and the owner is alerted."] },
  approve: { step: 2, ch: "owner", title: "Approve from the dashboard", file: "22-approvals-pending.png", kind: "desk", bullets: [
    "The pending registration shows the name, phone and delivery address.",
    "Approve creates the customer record; Reject sends a polite decline.",
    "The sidebar badge counts registrations waiting for review."] },
  freetext: { step: 3, ch: "wa", title: "Free-text order", file: "30-chat4-freetext-order.png", kind: "mobile", caption: LOGCAP, bullets: [
    "\"2 veg puff and 3 ladoo please\" matches no keyword, so it goes to the local language model.",
    "The model extracts items and quantities; a deterministic matcher checks them against the real product table.",
    "The bot echoes what it understood, with the total, and sends an \"Open cart\" button."] },
  cart: { step: 3, ch: "web", title: "The cart opens pre-filled", file: "23-whatsapp-cart-prefilled.png", kind: "mobile", bullets: [
    "The link opens the customer web app with 2 Veg Puff and 3 Ladoo already in the cart: \u20B981.",
    "The buyer can change quantities, add items from the menu, or save and continue later.",
    "The link is valid for 30 minutes."] },
  confirm: { step: 3, ch: "wa", title: "Confirmation, status and invoice", file: "30-chat5-confirm-status-invoice.png", kind: "mobile", caption: LOGCAP, bullets: [
    "A confirmation card lists the items and total, with Order status, Invoice and New order buttons.",
    "\"Status\" returns where the order is: here, received.",
    "\"Invoice\" sends a \"View invoice\" button to the customer's latest invoice."] },
  orders: { step: 4, ch: "owner", title: "Orders list", file: "03-orders.png", kind: "desk", bullets: [
    "Every order with customer, date, item count, total and a coloured status badge.",
    "Filter by status chip, by date, or by customer.",
    "Status flows received, preparing, ready, delivering; an order can be cancelled from any stage.",
    "\"New order\" opens the manual order form."] },
  invoicePhone: { step: 5, ch: "web", title: "Invoice opened from WhatsApp", file: "25-whatsapp-invoice.png", kind: "mobile", caption: "A fake demo number is shown.", bullets: [
    "The \"View invoice\" button opens the invoice: Demo Customer, order #79c4273c, \u20B981.",
    "The link lasts 24 hours and needs no login.",
    "To keep a copy, the buyer uses the browser's Share or Print option."] },
  billing: { step: 5, ch: "owner", title: "Billing overview", file: "09-billing.png", kind: "desk", bullets: [
    "Pick a range: this month, last month, last 7 days, last 30 days, or custom dates.",
    "Summary cards: revenue (\u20B91,699.00 from 5 orders here), customers, orders, cancelled.",
    "Cancelled orders are excluded from revenue.",
    "One row per customer; click through to their invoices."] },

  // appendix
  login: { step: 1, ch: "owner", title: "Owner sign-in", file: "01-login.png", kind: "desk", bullets: [
    "Email and password login for the owner; the session is a JWT.",
    "The login page is the only public dashboard route. Every other page sits behind a protected route.",
    "No open sign-up: the first account comes from a setup script and a superuser creates any others."] },
  categories: { step: 1, ch: "owner", title: "Categories", file: "10-settings.png", kind: "desk", bullets: [
    "Categories group products in forms and filters: savoury, sweet, cake, bread, other.",
    "Add a category, change its sort order or name, or deactivate it.",
    "The show-inactive toggle brings deactivated ones back into view."] },
  products: { step: 1, ch: "owner", title: "Products", file: "07-products.png", kind: "desk", bullets: [
    "The catalogue: name, description, category, unit price and availability today.",
    "Filter by active or inactive, by category, or show only what is available today.",
    "Sweet Porotta shows \"No\": the owner can mark an item off for the day without deleting it."] },
  customers: { step: 1, ch: "owner", title: "Customers (the buyers)", file: "06-customers.png", kind: "desk", caption: "The demo data uses sample names.", bullets: [
    "All customers with primary and secondary phone, channel and active status.",
    "Filter by All, WhatsApp, Voice only or Inactive, or search by name or phone.",
    "\"Add customer\" creates one manually; the row menu edits, deactivates, or opens the default order."] },
  defaults: { step: 1, ch: "owner", title: "Default order templates", file: "06c-default-order.png", kind: "desk", bullets: [
    "Each regular can have a usual order: here Anita's 3 Veg Puff and 2 Ladoo.",
    "Notes travel with the template, for example \"usually before 8 AM\".",
    "The template is marked \"used by the bot to draft daily messages\" and powers the manual \"Load default order\" button."] },
  landing: { step: 2, ch: "web", title: "The customer web app", file: "16-customer-landing.png", kind: "mobile", bullets: [
    "The customer app has no login. A link in WhatsApp is the credential.",
    "Opening the app without a link lands here and points the buyer back to WhatsApp.",
    "Built for phones; shown here at 390 \u00D7 844."] },
  ownerAlert: { step: 2, ch: "wa", title: "The owner is alerted on WhatsApp", file: "30-chat2-owner-approval.png", kind: "mobile", caption: LOGCAP + " A fake demo number is shown.", bullets: [
    "Submitting sends the owner a card: \"New registration: Demo Customer\" with an \"Open dashboard\" button.",
    "Once approved, the buyer receives \"you're approved\" with New order and Menu buttons.",
    "Both cards were delivered by Twilio to the demo phone."] },
  greeting: { step: 3, ch: "wa", title: "Greeting and today's menu", file: "30-chat3-greeting-menu.png", kind: "mobile", caption: LOGCAP, bullets: [
    "A known customer saying \"Hi\" gets a personal greeting with Reorder last, New order and Order status buttons.",
    "\"Menu\" returns today's available items grouped by category, with unit prices.",
    "These are keyword and button matches, answered instantly with no model involved."] },
  addItems: { step: 3, ch: "web", title: "Add items from the menu", file: "17-customer-menu.png", kind: "mobile", bullets: [
    "\"Add more items\" expands today's available menu, grouped by category.",
    "Each item shows its unit price: loaf, half kg, kg, piece.",
    "Tap + to add it to the cart above."] },
  reorderChat: { step: 3, ch: "wa", title: "Reorder, and when the bot is stuck", file: "30-chat6-reorder-fallback.png", kind: "mobile", caption: LOGCAP, bullets: [
    "\"Reorder last\" sends a link that pre-fills the previous order.",
    "A message the bot can't turn into an order, such as \"do you deliver on sundays?\", gets \"Sorry, I didn't catch that\".",
    "It then offers the three buttons so the buyer is never left in silence."] },
  reorder: { step: 3, ch: "web", title: "Reorder the last order", file: "12-customer-reorder.png", kind: "mobile", bullets: [
    "The reorder link pre-fills the last order: 3 Veg Puff and 2 Ladoo, \u20B984.",
    "Quantity steppers adjust each line and the total follows.",
    "One tap on \"Confirm & place order\" replaces typing the same message every morning."] },
  emptyCart: { step: 3, ch: "web", title: "Start from an empty cart", file: "11-customer-new-order.png", kind: "mobile", bullets: [
    "The \"New order\" button sends a link to an empty cart, valid for 30 minutes.",
    "The buyer builds the order from the menu; the total updates live.",
    "\"Save & continue later\" keeps the cart for the rest of the link's life."] },
  resume: { step: 3, ch: "web", title: "Resume a saved cart", file: "13-customer-edit.png", kind: "mobile", caption: "The route exists, but the bot does not currently send edit links.", bullets: [
    "An edit link reopens a cart that was saved in progress: \"picking up where you left off\".",
    "Here the saved cart has 4 Veg Puff and 3 Ladoo, \u20B9117.",
    "A cart with nothing saved shows a \"no cart in progress\" message instead."] },
  placed: { step: 3, ch: "web", title: "Order placed", file: "24-whatsapp-order-placed.png", kind: "mobile", bullets: [
    "\"Confirm & place order\" creates the order and consumes the link.",
    "The page confirms the order number and amount and sends the buyer back to WhatsApp.",
    "The order appears in the owner's dashboard right away."] },
  manualOrder: { step: 4, ch: "owner", title: "Create an order by hand", file: "04b-order-create.png", kind: "desk", bullets: [
    "For orders that arrive by phone or in person: pick a customer and an order date.",
    "\"Load default order\" pre-fills the customer's usual items in one click.",
    "Add products with quantities; subtotals and the total update as you go."] },
  track: { step: 4, ch: "owner", title: "Start tracking stock", file: "08b-inventory-track.png", kind: "desk", bullets: [
    "\"Track a product\" opens a picker: choose a product to start counting its stock.",
    "Once tracked, the table shows in-stock quantity and a warning level per product."] },
  custInvoices: { step: 5, ch: "owner", title: "A customer's invoices", file: "09b-billing-customer.png", kind: "desk", bullets: [
    "Invoices are generated per customer, per day.",
    "Anita Menon's 22 November orders roll up into one invoice, INV-20261122-b71c1f38.",
    "The row shows date, invoice number, number of orders and total."] },
  invoiceOwner: { step: 5, ch: "owner", title: "The invoice", file: "09c-billing-invoice.png", kind: "desk", caption: "There is no server-side PDF or CSV export.", bullets: [
    "Bill-to block with the customer's address, then each order's items with rate, quantity and amount.",
    "Per-order totals and a grand total of \u20B9180.00 across two orders.",
    "\"Print / Save as PDF\" uses the browser's print dialog."] },
  // empty or low-value screens, kept at the very end of the appendix
  dashboard: { step: 4, ch: "owner", title: "Dashboard: today at a glance", file: "02-dashboard.png", kind: "desk", caption: "The demo orders are dated 22 November, so this board is empty in the capture.", bullets: [
    "Four stat cards: pending, in progress, revenue today and cancelled.",
    "Today's order board groups orders by stage: received, preparing, ready, delivering.",
    "Counts of active customers, active products and products marked unavailable today."] },
  inventory: { step: 4, ch: "owner", title: "Inventory and prep list", file: "08-inventory.png", kind: "desk", caption: "Both lists are empty in the demo data. Stock is deducted as orders come in.", bullets: [
    "Stock counts are only for packed items that keep between days, such as ladoo packets or biscuits.",
    "Freshly baked items are not stocked; they appear in \"To make today\" instead.",
    "The prep list is totalled from today's orders so the chef knows what to bake."] },
  orderDetail: { step: 4, ch: "owner", title: "Order detail panel", file: "04a-order-detail.png", kind: "desk", bullets: [
    "Click a row to slide in the order: customer, status, line items with quantity and price, and notes.",
    "Prices are snapshotted when the order is created, so later price edits never rewrite history.",
    "Actions: cancel the order, edit it, or delete it."] },
};

const CORE = ["hi", "form", "approve", "freetext", "cart", "confirm", "orders", "invoicePhone", "billing"];
const APPENDIX = [
  "login", "categories", "products", "customers", "defaults",
  "landing", "ownerAlert",
  "greeting", "addItems", "reorderChat", "reorder", "emptyCart", "resume", "placed",
  "manualOrder", "track",
  "custInvoices", "invoiceOwner",
  "dashboard", "inventory", "orderDetail",
];
// every slide must be used exactly once
const used = [...CORE, ...APPENDIX];
if (new Set(used).size !== used.length || used.length !== Object.keys(D).length) throw new Error("slide list mismatch");

// =================================================================== CORE
pres.addSection({ title: "Core story" });
const CS = "Core story";

// 1 Title
{
  const s = pres.addSlide({ masterName: "DARK", sectionTitle: CS });
  s.addText("BakeriQ", { placeholder: "title" });
  s.addText("WhatsApp-first order management for a vendor bakery selling to other bakeries", { x: 0.9, y: 3.7, w: 11.5, h: 0.6, fontSize: 24, color: C.accent6, margin: 0, isTextBox: true });
  s.addText("The full flow, from a WhatsApp message to an invoice: bot, customer web app and owner dashboard", { x: 0.9, y: 4.5, w: 11.5, h: 0.5, fontSize: 16, color: C.background2, margin: 0, isTextBox: true });
  s.addText("Screens captured from the local development stack on 29 November 2026 with demo data.", { x: 0.9, y: 6.5, w: 11, h: 0.4, fontSize: 12, italic: true, color: C.background2, margin: 0, isTextBox: true });
}

// 2 What it is
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "What BakeriQ is", "A B2B application: a bakery that acts as a vendor, selling bakery items to other bakeries.");
  const cols = [
    ["The vendor", "One bakery, run by an owner with a chef. It makes the products and fulfils the orders.", C.accent1],
    ["The buyers", "Other bakeries that order from the vendor, often the same items again and again. The app calls them customers.", C.accent2],
    ["The channel", "WhatsApp. Buyers message in English or Manglish, and the bot turns the chat into a structured order.", C.accent4],
  ];
  const cw = 3.9, gap = 0.3;
  cols.forEach((c, i) => {
    const x = 0.5 + i * (cw + gap);
    card(s, x, 2.2, cw, 2.5);
    badge(s, x + 0.3, 2.5, i + 1, c[2]);
    s.addText(c[0], { x: x + 1.05, y: 2.5, w: cw - 1.3, h: 0.6, fontFace: "Cambria", fontSize: 20, bold: true, color: C.text1, valign: "middle", margin: 0, isTextBox: true });
    s.addText(c[1], { x: x + 0.3, y: 3.3, w: cw - 0.6, h: 1.3, fontSize: 15, color: C.text2, valign: "top", margin: 0, isTextBox: true });
  });
  card(s, 0.5, 5.0, 12.3, 1.6, C.text1);
  s.addText("The owner runs the vendor bakery from a web dashboard", { x: 0.9, y: 5.2, w: 11.5, h: 0.5, fontFace: "Cambria", fontSize: 20, bold: true, color: C.background1, margin: 0, isTextBox: true });
  s.addText("Today's orders, new-buyer approvals, products, stock and prep list, and per-customer billing with invoices. Single-tenant by design: one vendor, one owner, one chef.", { x: 0.9, y: 5.75, w: 11.5, h: 0.75, fontSize: 15, color: C.background2, valign: "top", margin: 0, isTextBox: true });
}

// 3 The need
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "The need: orders live in chat and in memory", "Vendors like this already take orders on WhatsApp. The problem is what happens after the message arrives.");
  const colW = 6.0;
  card(s, 0.5, 2.2, colW, 4.4);
  s.addText("Today", { x: 0.9, y: 2.4, w: colW - 0.8, h: 0.5, fontFace: "Cambria", fontSize: 22, bold: true, color: C.accent2, margin: 0, isTextBox: true });
  s.addText([
    { text: "Orders arrive as informal WhatsApp messages.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "Regular buyers just say \"the usual\"; the owner keeps it in their head.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "The chef bakes from a verbal handoff.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "Nothing is written down until billing time.", options: { bullet: { indent: 16 } } },
  ], { x: 0.9, y: 3.0, w: colW - 0.8, h: 3.4, fontSize: 16, color: C.text1, valign: "top", margin: 0, isTextBox: true });
  card(s, 6.8, 2.2, colW, 4.4, C.text1);
  s.addText("With BakeriQ", { x: 7.2, y: 2.4, w: colW - 0.8, h: 0.5, fontFace: "Cambria", fontSize: 22, bold: true, color: C.accent6, margin: 0, isTextBox: true });
  s.addText([
    { text: "The bot reads the message into a pre-filled cart the buyer confirms.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "\"The usual\" is a saved default order, one tap away.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "The chef reads a prep list built from the day's orders.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "Every order and invoice is recorded as it happens.", options: { bullet: { indent: 16 } } },
  ], { x: 7.2, y: 3.0, w: colW - 0.8, h: 3.4, fontSize: 16, color: C.background1, valign: "top", margin: 0, isTextBox: true });
}

// 4 Purpose
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "The purpose: a thin layer of structure", "Keep ordering on WhatsApp, where buyers already are, and add just enough system behind it.");
  const items = [
    ["Capture orders where buyers are", "No new app to install. The buyer chats as usual and confirms a cart in a small web page.", C.accent1],
    ["Give the owner control", "Approve new buyers from a phone, see today's orders, watch stock and read the prep list.", C.accent3],
    ["Remember the regulars", "Default order templates for repeat buyers, and a \"Reorder last\" button.", C.accent4],
    ["Keep a reliable record", "Prices are snapshotted on each order. Billing and invoices are per customer, per day.", C.accent2],
  ];
  const cw = 2.85, gap = 0.3;
  items.forEach((it, i) => {
    const x = 0.5 + i * (cw + gap);
    card(s, x, 2.2, cw, 4.3);
    badge(s, x + 0.3, 2.5, i + 1, it[2]);
    s.addText(it[0], { x: x + 0.3, y: 3.3, w: cw - 0.6, h: 1.0, fontFace: "Cambria", fontSize: 18, bold: true, color: C.text1, valign: "top", margin: 0, isTextBox: true });
    s.addText(it[1], { x: x + 0.3, y: 4.4, w: cw - 0.6, h: 1.9, fontSize: 14, color: C.text2, valign: "top", margin: 0, isTextBox: true });
  });
}

// 5 Why built + how
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "Why I built it, and how", null);
  const colW = 6.0;
  card(s, 0.5, 1.6, colW, 5.0);
  s.addText("Why I built it", { x: 0.9, y: 1.8, w: colW - 0.8, h: 0.5, fontFace: "Cambria", fontSize: 22, bold: true, color: C.accent2, margin: 0, isTextBox: true });
  s.addText([
    { text: "To replace a memory-and-chat routine with a working system, for a vendor bakery that sells to other bakeries.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "To build one product end to end: a WhatsApp bot with language-model parsing, two web apps, stock and billing.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 10 } },
    { text: "Built during a full-stack internship at Digital Mesh Softech, 16 May to 27 July 2026.", options: { bullet: { indent: 16 } } },
  ], { x: 0.9, y: 2.4, w: colW - 0.8, h: 4.0, fontSize: 15, color: C.text1, valign: "top", margin: 0, isTextBox: true });
  card(s, 6.8, 1.6, colW, 5.0, C.text1);
  s.addText("How it is built", { x: 7.2, y: 1.8, w: colW - 0.8, h: 0.5, fontFace: "Cambria", fontSize: 22, bold: true, color: C.accent6, margin: 0, isTextBox: true });
  s.addText([
    { text: "Backend: FastAPI, PostgreSQL, Redis and Celery, with JWT sign-in for the owner.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 8 } },
    { text: "Messaging: Twilio WhatsApp, with Content Templates for tappable buttons.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 8 } },
    { text: "Language model: Ollama running llama3.2:3b on the host, followed by a deterministic product matcher.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 8 } },
    { text: "Frontends: React and Vite, one owner dashboard and one token-based customer app.", options: { bullet: { indent: 16 }, breakLine: true, paraSpaceAfter: 8 } },
    { text: "Docker Compose for the stack and an ngrok tunnel for Twilio's webhook in development.", options: { bullet: { indent: 16 } } },
  ], { x: 7.2, y: 2.4, w: colW - 0.8, h: 4.0, fontSize: 15, color: C.background1, valign: "top", margin: 0, isTextBox: true });
}

// 6 Five steps
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "The full flow in five steps", "The rest of the deck follows one order through the system, switching between channels as the real flow does.");
  const steps = [
    ["1", "Set up", "Owner dashboard", "Sign in, categories, products, customers and their default orders.", C.accent3],
    ["2", "Onboard a buyer", "WhatsApp, web form, dashboard", "A new number says hi, registers, and the owner approves.", C.accent4],
    ["3", "Order", "WhatsApp and customer web app", "Chat or tap, confirm the cart, and get a confirmation.", C.accent1],
    ["4", "Fulfil", "Owner dashboard", "See the order, move its status, read the prep list.", C.accent3],
    ["5", "Bill", "WhatsApp and dashboard", "The buyer opens the invoice; the owner reviews billing.", C.accent2],
  ];
  const cw = 2.30, gap = 0.2;
  steps.forEach((st, i) => {
    const x = 0.5 + i * (cw + gap);
    card(s, x, 2.3, cw, 4.0);
    badge(s, x + 0.25, 2.55, st[0], st[4]);
    s.addText(st[1], { x: x + 0.25, y: 3.35, w: cw - 0.5, h: 0.8, fontFace: "Cambria", fontSize: 18, bold: true, color: C.text1, valign: "top", margin: 0, isTextBox: true });
    s.addText(st[2], { x: x + 0.25, y: 4.15, w: cw - 0.5, h: 0.6, fontSize: 12, bold: true, color: st[4], valign: "top", margin: 0, isTextBox: true });
    s.addText(st[3], { x: x + 0.25, y: 4.85, w: cw - 0.5, h: 1.3, fontSize: 14, color: C.text2, valign: "top", margin: 0, isTextBox: true });
  });
}

// 7 End-to-end diagram
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  s.addText("How BakeriQ works (end-to-end flow)", { placeholder: "title" });
  s.addText("Follow the numbers: one WhatsApp message becomes a structured order the owner can act on.", { x: 0.5, y: 1.15, w: 12.3, h: 0.4, fontSize: 14, color: C.text2, margin: 0, isTextBox: true });

  const arrow = (x, y, w, h, both) => {
    const line = { color: C.accent5, width: 2.25, endArrowType: "triangle" };
    if (both) line.beginArrowType = "triangle";
    s.addShape(pres.shapes.LINE, { x, y, w, h, line, objectName: "Arrow" });
  };
  const bus = (x, y, w, h) => s.addShape(pres.shapes.LINE, { x, y, w, h, line: { color: C.accent5, width: 2.25 }, objectName: "Connector" });
  const node = (x, y, w, h, n, color, title, sub, desc) => {
    card(s, x, y, w, h);
    badge(s, x + 0.2, y + 0.2, n, color, 0.5);
    s.addText(title, { x: x + 0.85, y: y + 0.15, w: w - 1.0, h: 0.6, fontFace: "Cambria", fontSize: 15, bold: true, color: C.text1, valign: "middle", margin: 0, isTextBox: true });
    const runs = [];
    if (sub) runs.push({ text: sub, options: { bold: true, color: C.accent5, breakLine: true } });
    runs.push({ text: desc, options: {} });
    s.addText(runs, { x: x + 0.2, y: y + 0.9, w: w - 0.4, h: h - 1.0, fontSize: 12, color: C.text2, valign: "top", margin: 0, isTextBox: true });
  };
  const label = (text, x, y, w, h, valign, align) => s.addText(text, { x, y, w, h, fontSize: 11, italic: true, color: C.accent5, align: align || "center", valign: valign || "middle", margin: 0, isTextBox: true, objectName: "Arrow label" });

  // tier 1: chat side
  const y1 = 1.7, h1 = 1.9, w1 = 3.0;
  node(0.5, y1, w1, h1, 1, C.accent4, "Buyer on WhatsApp", null, "Texts an order in English or Manglish, or taps buttons. No app to install.");
  node(5.15, y1, w1, h1, 2, C.accent5, "Twilio", null, "Forwards incoming messages to our server and sends tappable button cards back.");
  node(9.8, y1, w1, h1, 3, C.text1, "BakeriQ Backend", "FastAPI + PostgreSQL", "The brain: identifies the buyer, builds carts, and stores orders, stock and invoices.");
  const ymid = y1 + h1 / 2;
  arrow(3.5, ymid, 1.65, 0, true);
  arrow(8.15, ymid, 1.65, 0, true);
  label("Official WhatsApp messaging bridge", 3.55, ymid - 0.8, 1.55, 0.72, "bottom");
  label("Webhook (ngrok tunnel in local dev)", 8.2, ymid - 0.8, 1.55, 0.72, "bottom");

  // branches from backend
  const yBus = 4.05, y2 = 4.5, h2 = 1.85, w2 = 2.55, cx = 11.3;
  const xs = { llama: 0.5, match: 3.75, web: 7.1, dash: cx - w2 / 2 };
  bus(cx, y1 + h1, 0, yBus - (y1 + h1));
  bus(xs.llama + w2 / 2, yBus, cx - (xs.llama + w2 / 2), 0);
  [xs.llama + w2 / 2, xs.web + w2 / 2, cx].forEach((x) => arrow(x, yBus, 0, y2 - yBus, false));
  label("Messages it can't match", xs.llama, 3.68, w2, 0.3, "bottom");
  label("Sends a one-tap link", xs.web, 3.68, w2, 0.3, "bottom");
  label("Shows live data", cx + 0.15, 3.68, 1.45, 0.3, "bottom", "left");

  node(xs.llama, y2, w2, h2, 4, C.accent1, "Local Llama AI", "Ollama, runs locally", "Reads messy chat text into items and quantities. \u20B90 API cost.");
  node(xs.match, y2, w2, h2, 5, C.accent1, "Menu Matcher", "Deterministic check", "Verifies items and prices against the real product catalog.");
  arrow(xs.llama + w2, y2 + h2 / 2, xs.match - (xs.llama + w2), 0, false);
  node(xs.web, y2, w2, h2, 6, C.accent2, "Customer Web App", "Phone browser", "One-tap tokenised link opens a pre-filled cart or invoice. No login needed.");
  node(xs.dash, y2, w2, h2, 7, C.accent3, "Owner Web Dashboard", "Owner's web app", "Live orders, buyer approvals, chef prep list, stock and daily billing.");

  s.addText("The AI is only used when a message is not a simple keyword or button tap.", { x: 0.5, y: 6.5, w: 12.3, h: 0.35, fontSize: 12, italic: true, color: C.accent5, margin: 0, isTextBox: true });
}

// 8 FAQ
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "Key design choices (FAQ)", "Three questions a reviewer usually asks, in plain English.");
  const faq = [
    ["What is Twilio?", "Twilio is the official digital postman between WhatsApp and our server.",
      "WhatsApp does not let custom software talk to it directly. Twilio receives the buyer's message, hands it to BakeriQ, and carries the reply back, including tappable button cards.", C.accent4],
    ["Why WhatsApp instead of a standalone mobile app?", "Buyers already place their daily orders on WhatsApp.",
      "Asking small shops to install a new app and remember a login hurts adoption. With BakeriQ they stay in WhatsApp, and a secure one-time link opens their cart or invoice in the phone browser.", C.accent1],
    ["Why does it run locally instead of live in the cloud?", "It is an internship prototype built to prove the whole flow at \u20B90 hosting and \u20B90 AI cost.",
      "The language model runs locally through Ollama, and everything is containerised with Docker Compose, so going live is a deployment task, not a rebuild.", C.accent3],
  ];
  const cw = 3.9, gap = 0.3;
  faq.forEach((f, i) => {
    const x = 0.5 + i * (cw + gap);
    card(s, x, 2.0, cw, 4.0);
    badge(s, x + 0.3, 2.25, "?", f[3], 0.6);
    s.addText(f[0], { x: x + 1.05, y: 2.2, w: cw - 1.3, h: 0.9, fontFace: "Cambria", fontSize: 17, bold: true, color: C.text1, valign: "middle", margin: 0, isTextBox: true });
    s.addText([
      { text: f[1], options: { bold: true, breakLine: true, paraSpaceAfter: 10 } },
      { text: f[2], options: {} },
    ], { x: x + 0.3, y: 3.4, w: cw - 0.6, h: 2.5, fontSize: 14, color: C.text1, valign: "top", margin: 0, isTextBox: true });
  });
}

// 9.. happy path walkthrough
CORE.forEach((id) => flowSlide(D[id], CS, false));


// What's left to go live (last slide of the core story)
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: CS });
  wideTitle(s, "What's left to go live", "The order flow works end to end. What remains is deployment, operations and a few planned features.");
  const bl = (items, color) => items.map((it, i) => [
    { text: it[0] + " ", options: { bold: true, bullet: { indent: 16 } } },
    { text: it[1], options: { breakLine: i < items.length - 1, paraSpaceAfter: 8 } },
  ]).flat();
  const colL = 7.0, colR = 5.0;
  card(s, 0.5, 1.95, colL, 4.3);
  s.addText("Before launch", { x: 0.9, y: 2.1, w: colL - 0.8, h: 0.45, fontFace: "Cambria", fontSize: 22, bold: true, color: C.accent2, margin: 0, isTextBox: true });
  s.addText(bl([
    ["Hosting and routing.", "No hosted target or proxy config yet; /app, /web and /api routing comes from the dev proxy."],
    ["A permanent address.", "Replace the ngrok tunnel with a real domain. Button cards bake in their URLs, so recreate them."],
    ["Production WhatsApp sender.", "Move off the Twilio sandbox (join code, 50 messages a day) to an approved sender."],
    ["Real accounts and secrets.", "Retire the seeded dev login, create the owner with the setup script, set production keys."],
    ["Somewhere for the AI to run.", "Ollama runs on the dev machine today; the live setup needs a host for it."],
    ["A safety net.", "CI for the test suite, backups and monitoring. None exist yet."],
  ]), { x: 0.9, y: 2.7, w: colL - 0.8, h: 3.5, fontSize: 14, color: C.text1, valign: "top", margin: 0, isTextBox: true });
  card(s, 7.8, 1.95, colR, 4.3, C.text1);
  s.addText("Planned next", { x: 8.2, y: 2.1, w: colR - 0.8, h: 0.45, fontFace: "Cambria", fontSize: 22, bold: true, color: C.accent6, margin: 0, isTextBox: true });
  s.addText(bl([
    ["Order notifications.", "Alert the owner on new orders; tell buyers as status changes."],
    ["Receipts and exports.", "PDF receipts, CSV export and monthly invoices."],
    ["Editable bakery details.", "Invoice header comes from config today."],
    ["Roles.", "Every account is staff-level for now."],
  ]), { x: 8.2, y: 2.7, w: colR - 0.8, h: 3.5, fontSize: 14, color: C.background1, valign: "top", margin: 0, isTextBox: true });
  s.addText("The stack already runs from Docker Compose with 418 backend tests, but that setup is development-shaped (hot reload, dev servers). Going live needs a production build and hosting, not a rewrite.", { x: 0.5, y: 6.4, w: 12.3, h: 0.5, fontSize: 12, italic: true, color: C.accent5, margin: 0, isTextBox: true });
}

// ============================================================= APPENDIX
pres.addSection({ title: "Appendix" });
{
  const s = pres.addSlide({ masterName: "DARK", sectionTitle: "Appendix" });
  s.addText("Appendix", { placeholder: "title" });
  s.addText("Setup, Edge Cases & Additional Screens", { x: 0.9, y: 3.7, w: 11.5, h: 0.6, fontSize: 24, color: C.accent6, margin: 0, isTextBox: true });
  s.addText(APPENDIX.length + " more screens in flow order (empty states last), plus a live phone-demo script.", { x: 0.9, y: 4.5, w: 11.5, h: 0.5, fontSize: 16, color: C.background2, margin: 0, isTextBox: true });
}

// Live phone demo script (first slide of the appendix)
{
  const s = pres.addSlide({ masterName: "WIDE", sectionTitle: "Appendix" });
  wideTitle(s, "Run it live on a phone", "Play the buyer on WhatsApp while the owner's dashboard runs on the laptop. About 8 to 10 minutes.");
  const left = [
    ["1", "Send Hi", "Get the Register now card, fill the form."],
    ["2", "Say hi again, tap Menu", "Greeting buttons, then today's menu."],
    ["3", "Type a free-text order", "\"2 veg puff and 3 ladoo please\", read by the local AI."],
    ["4", "Open the cart, confirm", "No login; the link is the credential."],
    ["5", "Tap Order status, then Invoice", "Status and the invoice, from buttons."],
  ];
  const right = [
    ["A", "Approve the new buyer", "Approvals page, one tap."],
    ["B", "Watch the order arrive", "Orders page, open the detail panel."],
    ["C", "Mark as Preparing", "The phone's Order status now says Preparing."],
    ["D", "Show billing and invoices", "Per customer, per day."],
  ];
  const col = (x, w, head, items, color, dark) => {
    card(s, x, 1.95, w, 4.35, dark ? C.text1 : undefined);
    s.addText(head, { x: x + 0.4, y: 2.1, w: w - 0.8, h: 0.5, fontFace: "Cambria", fontSize: 22, bold: true, color: dark ? C.accent6 : color, margin: 0, isTextBox: true });
    items.forEach((it, i) => {
      const y = 2.8 + i * 0.68;
      badge(s, x + 0.4, y + 0.02, it[0], color, 0.5);
      s.addText([
        { text: it[1], options: { bold: true, breakLine: true } },
        { text: it[2], options: { fontSize: 12 } },
      ], { x: x + 1.05, y, w: w - 1.4, h: 0.62, fontSize: 14, color: dark ? C.background1 : C.text1, valign: "middle", margin: 0, isTextBox: true });
    });
  };
  col(0.5, 7.0, "On the phone (the buyer)", left, C.accent4, false);
  col(7.8, 5.0, "On the laptop (the owner)", right, C.accent3, true);
  s.addText("Full script, timings and fixes: docs/MOBILE-DEMO.md. Before you start, double-click demo.bat: it starts everything and checks it.", { x: 0.5, y: 6.45, w: 12.3, h: 0.4, fontSize: 12, italic: true, color: C.accent5, margin: 0, isTextBox: true });
}

APPENDIX.forEach((id) => flowSlide(D[id], "Appendix", true));

(async () => {
  await pres.writeFile({ fileName: OUT });
  await applyTheme(OUT, THEME);
  console.log("wrote", OUT, "slides:", CORE.length + APPENDIX.length + 8 + 3);
})();
