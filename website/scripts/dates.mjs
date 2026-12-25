// Runs after next build. Writes out/sitemap.xml with the day each page's own text last changed.
// data/page-dates.json keeps a fingerprint and a day per page, and is committed. The shared header and footer do not count as a change.
import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, writeFileSync } from "node:fs";

const SITE = "https://screenshot.space";
const store = new URL("../data/page-dates.json", import.meta.url);
const out = new URL("../out/", import.meta.url);
const old = existsSync(store) ? JSON.parse(readFileSync(store, "utf8")) : {};
const today = new Date().toISOString().slice(0, 10);

const text = (html) =>
  html
    .replace(/<(script|style|header|footer)\b[\s\S]*?<\/\1>/g, " ")
    .replace(/^[\s\S]*?<body[^>]*>/, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/\s+/g, " ")
    .trim();

const now = {};
for (const file of readdirSync(out, { recursive: true }).filter((f) => f.endsWith(".html")).sort()) {
  const html = readFileSync(new URL(file, out), "utf8");
  const canonical = html.match(/<link rel="canonical" href="([^"]+)"/)?.[1];
  if (!canonical || /<meta name="robots" content="[^"]*noindex/.test(html)) continue; // 404 and the old demo
  const path = canonical.replace(SITE, "") || "/";
  const hash = createHash("sha256").update(text(html)).digest("hex").slice(0, 16);
  now[path] = old[path]?.hash === hash ? old[path] : { hash, changed: today };
}
writeFileSync(store, JSON.stringify(now, null, 2) + "\n");
const urls = Object.entries(now).map(([path, { changed }]) => `  <url><loc>${SITE}${path}</loc><lastmod>${changed}</lastmod></url>`);
writeFileSync(new URL("sitemap.xml", out), `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join("\n")}\n</urlset>\n`);
console.log(`sitemap.xml: ${urls.length} pages`);
