// Draws public/og.png, the picture shown when a link to the site is shared. Run by hand after a design change: node scripts/og.mjs
import { readFileSync } from "node:fs";
import { chromium } from "playwright-core";

const icon = readFileSync(new URL("../public/icon-256.png", import.meta.url)).toString("base64");
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1200, height: 630 } });
await page.setContent(`<link href="https://fonts.googleapis.com/css2?family=Roboto+Mono:wght@400;600&display=block" rel="stylesheet">
<body style="margin:0;width:1200px;height:630px;box-sizing:border-box;padding:80px;display:flex;flex-direction:column;justify-content:space-between;background:linear-gradient(#fff,#f1f2f4);font-family:'Roboto Mono';color:#111827">
<div style="display:flex;align-items:center;gap:24px;font-size:34px;font-weight:600"><img src="data:image/png;base64,${icon}" width="88">screenshot.space</div>
<div style="font-size:92px;font-weight:600;letter-spacing:-4px;line-height:1.08">Screenshots<br>made simple</div>
<div style="font-size:30px;color:#6b7280">Free, open source screenshot app for Mac</div>`, { waitUntil: "networkidle" });
await page.evaluate(() => document.fonts.ready);
await page.screenshot({ path: new URL("../public/og.png", import.meta.url).pathname });
await browser.close();
