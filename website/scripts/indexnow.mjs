// Tells Bing and the other IndexNow search engines about every page in the live sitemap: npm run indexnow
import { readdirSync } from "node:fs";

const HOST = "screenshot.space";
const key = readdirSync(new URL("../public/", import.meta.url)).find((f) => /^[0-9a-f]{32}\.txt$/.test(f)).slice(0, 32);
const keyLocation = `https://${HOST}/${key}.txt`;
if ((await (await fetch(keyLocation)).text()).trim() !== key) throw new Error("The key file is not live yet");
const xml = await (await fetch(`https://${HOST}/sitemap.xml`)).text();
const urlList = [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
if (!urlList.length) throw new Error("No pages in the live sitemap");
const res = await fetch("https://api.indexnow.org/indexnow", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ host: HOST, key, keyLocation, urlList }) });
console.log("IndexNow", res.status, `${urlList.length} pages`, (await res.text()).slice(0, 200));
if (res.status > 202) process.exitCode = 1;
