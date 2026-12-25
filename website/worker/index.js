// Serves the static site in out/, sends www and http to https://screenshot.space, and answers /visit-location for the visit count.
import { HOSTING } from "./hosting.js";

const HOST = "screenshot.space";

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
      "cross-origin-resource-policy": "same-origin",
      "x-robots-tag": "noindex",
    },
  });

/** Country, region, city and network type of a visit, worked out by Cloudflare. The IP address is never read, returned or stored here. */
function location(request, url, live) {
  const from = request.headers.get("origin");
  const site = request.headers.get("sec-fetch-site");
  if (!live || (from && from !== url.origin) || (site && site !== "same-origin")) return json({ error: "Only for our own pages" }, 403);
  if (request.method !== "GET") return json({ error: "Use GET" }, 405);
  const { country, region, city, asn } = request.cf ?? {};
  return json({
    country: /^[A-Z]{2}$/.test(country) && country !== "XX" ? country : null,
    region: region || null,
    city: city || null,
    network_type: asn ? (HOSTING.has(Number(asn)) ? "hosting" : "other") : null,
  });
}

const worker = {
  async fetch(request, env) {
    const url = new URL(request.url);
    const live = url.hostname === HOST;
    if ((live && url.protocol === "http:") || url.hostname === `www.${HOST}`) {
      url.hostname = HOST;
      url.protocol = "https:";
      url.port = "";
      return Response.redirect(url.href, 301);
    }
    if (url.pathname === "/visit-location") return location(request, url, live);
    const res = await env.ASSETS.fetch(request);
    if (live) return res;
    // the workers.dev copy must not compete with the real address in search
    const copy = new Response(res.body, res);
    copy.headers.set("x-robots-tag", "noindex");
    return copy;
  },
};
export default worker;
