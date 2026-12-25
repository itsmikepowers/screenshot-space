// Checks the built site in out/ and the Worker. Run after npm run build.
import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { test } from "node:test";
import worker from "../worker/index.js";

const SITE = "https://screenshot.space";
const out = new URL("../out/", import.meta.url);
const read = (f) => readFileSync(new URL(f, out), "utf8");
const urls = [...read("sitemap.xml").matchAll(/<loc>([^<]+)<\/loc><lastmod>(\d{4}-\d\d-\d\d)<\/lastmod>/g)].map((m) => m[1]);
const file = (path) => (path === "/" ? "index.html" : `${path.slice(1)}.html`);
const paths = urls.map((u) => new URL(u).pathname);
const html = Object.fromEntries(paths.map((p) => [p, read(file(p))]));

test("the sitemap has every page", () => {
  assert.equal(paths.length, 10);
  assert.ok(["/", "/pricing", "/contact", "/privacy", "/guide"].every((p) => paths.includes(p)));
});

test("each page has its own title, description, canonical address, share image and one h1", () => {
  const seen = new Set();
  for (const [p, h] of Object.entries(html)) {
    const title = h.match(/<title>([^<]+)</)[1];
    const description = h.match(/<meta name="description" content="([^"]+)"/)[1];
    assert.ok(title.length <= 60, `${p}: title of ${title.length}`);
    assert.ok(description.length >= 90 && description.length <= 160, `${p}: description of ${description.length}`);
    assert.ok(!seen.has(title) && !seen.has(description), p);
    seen.add(title).add(description);
    assert.equal(h.match(/<link rel="canonical" href="([^"]+)"/)[1].replace(/\/$/, ""), (SITE + p).replace(/\/$/, ""));
    assert.match(h, /<meta property="og:image" content="https:\/\/screenshot\.space\/og\.png"/);
    assert.equal(h.match(/<h1/g).length, 1, p);
    assert.match(h, /src="\/analytics\.js"/);
  }
});

test("every link inside the site leads to a page, a file or a heading that exists", () => {
  for (const [p, h] of Object.entries(html))
    for (const [, href] of h.matchAll(/<a [^>]*href="(\/[^"]*|#[^"]*)"/g)) {
      const [path, id] = href.split("#");
      const target = path || p;
      assert.ok(html[target], `${p} links to ${href}`);
      if (id) assert.ok(html[target].includes(`id="${id}"`), `${p} links to ${href}`);
    }
});

test("structured data is valid and claims only what is true", () => {
  for (const h of Object.values(html)) for (const [, d] of h.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)) JSON.parse(d);
  const app = JSON.parse(html["/"].match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1]);
  assert.equal(app["@type"], "SoftwareApplication");
  assert.equal(app.offers.price, "0");
  assert.ok(!("aggregateRating" in app) && !("review" in app));
});

test("the download is the version the site names, and the license exists", () => {
  const version = html["/"].match(/Version (?:<!-- -->)?([\d.]+)/)[1];
  assert.ok(html["/"].includes(`/releases/ScreenshotSpace-${version}.dmg`));
  assert.ok(existsSync(new URL(`../../releases/ScreenshotSpace-${version}.dmg`, import.meta.url)));
  assert.match(readFileSync(new URL("../../LICENSE", import.meta.url), "utf8"), /^MIT License/);
});

test("no page shows a person's name or a personal address", () => {
  for (const [p, h] of Object.entries(html)) {
    const text = h.replace(/<script[\s\S]*?<\/script>/g, "").replace(/<[^>]+>/g, " ");
    assert.ok(!/powers|gmail/i.test(text), p);
    assert.deepEqual([...new Set(h.match(/[\w.+-]+@[\w-]+\.[a-z]+/g) ?? [])].filter((m) => m !== "contact@screenshot.space"), [], p);
  }
});

test("robots.txt, llms.txt, the 404 page and the IndexNow key are there", () => {
  assert.match(read("robots.txt"), /Sitemap: https:\/\/screenshot\.space\/sitemap\.xml/);
  assert.ok(!/Disallow/.test(read("robots.txt")));
  assert.ok(paths.every((p) => read("llms.txt").includes(`(${SITE}${p})`)));
  assert.match(read("404.html"), /Page not found/);
  const key = readdirSync(out).find((f) => /^[0-9a-f]{32}\.txt$/.test(f));
  assert.equal(read(key), key.slice(0, 32));
});

const env = { ASSETS: { fetch: async () => new Response("page") } };
const ask = (url, init = {}) => {
  const r = new Request(url, init);
  Object.defineProperty(r, "cf", { value: { country: "US", region: "California", city: "Fresno", asn: 16509 } });
  return worker.fetch(r, env);
};

test("www and http go to the main address with a 301", async () => {
  for (const from of ["https://www.screenshot.space/pricing?a=1", "http://screenshot.space/pricing?a=1", "http://www.screenshot.space/pricing?a=1"]) {
    const r = await ask(from);
    assert.deepEqual([r.status, r.headers.get("location")], [301, `${SITE}/pricing?a=1`]);
  }
});

test("only the real address may be indexed", async () => {
  assert.equal((await ask(`${SITE}/`)).headers.get("x-robots-tag"), null);
  assert.equal((await ask("https://screenshot-space.example.workers.dev/")).headers.get("x-robots-tag"), "noindex");
});

test("the visit location never holds the IP address and answers only our pages", async () => {
  const r = await ask(`${SITE}/visit-location`, { headers: { "cf-connecting-ip": "203.0.113.9" } });
  assert.deepEqual(await r.json(), { country: "US", region: "California", city: "Fresno", network_type: "hosting" });
  assert.equal((await ask(`${SITE}/visit-location`, { headers: { origin: "https://example.com" } })).status, 403);
});
