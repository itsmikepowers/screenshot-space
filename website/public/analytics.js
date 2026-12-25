/* Visitor counts through PostHog, without cookies or browser storage.
 * This counts the website only. The Mac app has no analytics.
 * Page changes made by Next.js without a reload count too (src/components/page-views.tsx).
 * Sends page views, page leaves and outbound_click {url, link_host, sister}. Never sends what a visitor types.
 * Every event also carries geo_country, geo_region, geo_city and network_type ("hosting" or "other"), when known, and visitor_agent, the browser's user agent.
 * The place comes from /visit-location on this site (worker/index.js), which works it out from the connection and never gives out the IP address. */
const SITES = "deckcosts lawnrates tilecosts patiocosts pavingcosts nocodecosts leadgencosts countyranks skiranks atspricing voipcosts cloudcosttools devopscosts ecomcosts furnacebids paintercosts flooringrates grocerycharts districtranks airportranks rentalranks tuitionatlas exportcharts smallconvert sketchrocks cliprocks tablecharts carrentalcosts destinationranks stayranks cruiseranks wheniscrowded allinclusiveranks".split(" ").map((s) => s + ".com");
const HOME = "screenshot.space";
const bare = (h) => h.toLowerCase().replace(/^www\./, "");

/* Email addresses and phone numbers, also when percent-encoded. */
const EMAIL = /[^\s/@:]+@[^\s/@]+\.[a-z]{2,}/i;
const PHONE = /(^|[^\d])(\+?\d{1,3}[-. ]?)?\(?\d{3}\)?[-. ]?\d{3}[-. ]?\d{4}(?!\d)/;
const decoded = (path) => { try { return decodeURIComponent(path); } catch { return path; } };
const cleanPath = (path) => { const d = decoded(path); return EMAIL.test(d) || PHONE.test(d) ? "/" : path.replace(/[?#].*$/s, ""); };
/** The address without its query string, hash or login; only the origin when the path holds an email address or phone number. */
const clean = (href) => { const u = new URL(href); return u.origin + cleanPath(u.pathname); };

/* Ad-click IDs identify a person's click, and search words are typed text. Campaign names (utm_*) stay. */
const DROP = /^(\$initial_|\$session_entry_)?(\w*clid|\w*clkid|\w*_cid|gclsrc|gbraid|wbraid|gad_source|li_fat_id|epik|sccid|oppref|bfcid|igshid|_kx|ph_keyword)$/;
const UTM = /^(\$initial_|\$session_entry_)?utm_/;
function scrub(props) {
  for (const [k, v] of Object.entries(props ?? {})) {
    if (DROP.test(k)) delete props[k];
    else if (typeof v !== "string") continue;
    else if (UTM.test(k)) { if (EMAIL.test(decoded(v))) delete props[k]; }
    else if (/^https?:/i.test(v)) { try { props[k] = clean(v); } catch { delete props[k]; } }
    else if (/pathname$/.test(k)) props[k] = cleanPath(v);
  }
}

// Real visitors on the live site only: not localhost, workers.dev or automated browsers.
if (bare(location.hostname) === HOME && location.protocol === "https:" && !navigator.webdriver) {
  let ph, starting = false, dead = false, page = null, queue = [], where = {};

  const send = (event, props) => {
    if (dead || !page) return;
    const item = { event, props, page };
    if (ph) capture(item); else queue.push(item);
  };
  let sending = null; // the page an event belongs to, which can differ from the address bar when it waited in the queue
  function capture({ event, props, page }) {
    sending = page;
    try { ph.capture(event, props, { send_instantly: true, transport: "sendBeacon" }); } catch {} finally { sending = null; }
  }

  /** Counts the page now in the address bar, unless only its query string or hash changed. */
  let path = null, last = null, pending = 0;
  function visit() {
    if (location.pathname === path) return;
    leave();
    const first = path === null;
    path = location.pathname;
    // Without a reload document.referrer never changes, so later pages would all look like new arrivals from outside.
    const from = first ? null : last ? last.url : "$direct";
    page = last = { url: clean(location.href), path: cleanPath(path), title: document.title, from };
    if (first) counted(); else settle(0);
    begin();
  }
  /** Next.js changes the title just after the address, so wait for it, at most 2 seconds. */
  function settle(tries) {
    pending = setTimeout(() => {
      page.title = document.title;
      if (page.title || tries > 5) counted(); else settle(tries + 1);
    }, 300);
  }
  function counted() {
    clearTimeout(pending);
    pending = 0;
    send("$pageview");
  }
  /** The end of a page left without a reload. The library reports the last page itself. */
  function leave() {
    if (!page) return;
    if (pending) { page.title = ""; counted(); }
    send("$pageleave");
    page = null;
  }

  const link = (e) => {
    if (!e.isTrusted || (e.type === "auxclick" && e.button !== 1)) return;
    const a = e.target instanceof Element && e.target.closest("a[href]");
    if (!a || !/^https?:$/.test(a.protocol) || bare(a.hostname) === HOME) return;
    const host = bare(a.hostname);
    if (pending) counted();
    send("outbound_click", { url: clean(a.href), link_host: host, ...(SITES.includes(host) ? { sister: true } : {}) });
  };

  function beforeSend(event) {
    const on = sending ?? page;
    if (!event || !on) return null;
    const p = event.properties;
    p.$current_url = on.url;
    p.$pathname = on.path;
    if ("title" in p) { if (on.title) p.title = on.title; else delete p.title; }
    // Each page's reading depth goes with its own page leave, as on a full load.
    if (event.event === "$pageview") { for (const k of Object.keys(p)) if (/^\$prev_pageview_/.test(k)) delete p[k]; }
    else if ("$prev_pageview_pathname" in p) p.$prev_pageview_pathname = on.path;
    if (on.from !== null) {
      p.$referrer = on.from;
      p.$referring_domain = on.from === "$direct" ? "$direct" : location.host;
      for (const k of Object.keys(p)) if (/^utm_/.test(k)) delete p[k]; // the tag belongs to the page it arrived on
    }
    for (const props of [p, event.$set, event.$set_once, p.$set, p.$set_once]) scrub(props);
    Object.assign(event.properties, where, { visitor_agent: navigator.userAgent });
    return event;
  }

  /** Asks once per full load where the visit comes from. An answer that comes late still goes with later events. */
  const locate = async () => {
    try {
      const r = await fetch("/visit-location", { cache: "no-store", credentials: "omit", priority: "low" }), w = r.ok ? await r.json() : {};
      for (const [k, v] of [["geo_country", w.country], ["geo_region", w.region], ["geo_city", w.city], ["network_type", w.network_type]]) if (v && typeof v === "string") where[k] = v;
    } catch { await new Promise((done) => setTimeout(done)); } // no answer: events go without a place. Leaving the page also ends up here; the pause lets the flush() on leaving go first.
  };

  const start = async () => {
    try {
      const located = Promise.race([locate(), new Promise((done) => setTimeout(done, 800))]);
      let lib, ready = false, shown = document.visibilityState === "visible";
      /** Sends what waited, once. A page opened in a background tab counts once it is looked at. */
      const flush = () => {
        if (ph || !lib || !shown) return;
        ph = lib;
        for (const item of queue) capture(item);
        queue = [];
      };
      // Someone who leaves during the wait is counted on the way out. These come before the library's own listeners, so the view goes ahead of the page leave.
      document.addEventListener("visibilitychange", () => { if (document.visibilityState === "hidden") flush(); else { shown = true; if (ready) flush(); } });
      addEventListener("pagehide", flush);
      const { posthog } = await import("/posthog-1.467.8.js");
      posthog.init("phc_v7rtuHmAW7FjMR4FQLZfekeqAiCk52A5raZ2FApv679a", {
        api_host: "https://us.i.posthog.com",
        cookieless_mode: "always",
        person_profiles: "never",
        persistence: "memory",
        capture_pageview: false, // visit() counts pages; the library only knows about full loads
        capture_pageleave: true,
        autocapture: false,
        rageclick: false,
        capture_dead_clicks: false,
        capture_heatmaps: false,
        capture_performance: false,
        capture_exceptions: false,
        disable_session_recording: true,
        disable_surveys: true,
        disable_product_tours: true,
        disable_external_dependency_loading: true,
        advanced_disable_flags: true,
        before_send: beforeSend,
        loaded(p) { lib = p; },
      });
      await located;
      ready = true;
      flush();
    } catch { dead = true; queue = []; } // blocked or failed: the page works the same without it
  };
  // After the page has loaded and gone quiet.
  function begin() {
    if (starting) return;
    starting = true;
    const later = () => (window.requestIdleCallback ? requestIdleCallback(start, { timeout: 3000 }) : setTimeout(start, 1000));
    if (document.readyState === "complete") later(); else addEventListener("load", later, { once: true });
  }

  for (const type of ["click", "auxclick"]) addEventListener(type, link, true);
  addEventListener("screenshot-space:page", visit);
  addEventListener("pagehide", () => { if (pending) counted(); }, true);
  visit();
}
