# screenshot.space

The website of Screenshot Space: a static Next.js site, served by the Cloudflare Worker `screenshot-space`.

```sh
npm install
npm run dev       # http://localhost:3000
npm run build     # writes out/, and the day each page last changed to data/page-dates.json
npm test          # checks out/ and the Worker
npm run lint
npm run preview   # the built site in a local Worker
npm run deploy    # build, test, deploy. Stops at the first failure
npm run indexnow  # after a deploy: tells Bing and others about every page
```

- **Pages:** titles, descriptions, canonical addresses, the footer, the sitemap and llms.txt all come from `src/lib/pages.ts`. Text pages use `src/components/article.tsx`.
- **App version and links:** `src/lib/config.ts`. The guide describes the version offered for download, not unreleased code.
- **Dates:** commit `data/page-dates.json` after a deploy. A date moves only when the page's own text changes.
- **Worker:** `worker/index.js` sends www and http to https://screenshot.space, keeps the workers.dev copy out of search, and gives the visit count an approximate location.
- **Visit count:** `public/analytics.js` counts page views and clicks to other sites through PostHog, without cookies. If you change what it counts, change `/privacy` too. The app itself has no analytics.
- **Undo a deploy:** `npx wrangler rollback` brings the version before back.
