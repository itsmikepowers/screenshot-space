import { config } from "@/lib/config";
import { absolute, allPages, type Page } from "@/lib/pages";

export const dynamic = "force-static";

const line = (p: Page) => `- [${p.h1}](${absolute(p.path)}): ${p.description}`;

export function GET() {
  return new Response(`# Screenshot Space

> A free, open source screenshot app for Mac. Tap Option to capture the whole screen, hold Option to select an area. Each screenshot is copied to the clipboard, saved in one gallery and searchable by the text inside it.

- Price: free, no account, no ads
- Needs: macOS 13 or later on a Mac with Apple silicon. No Intel or Windows version.
- Version: ${config.appVersion}
- License: MIT (${config.licenseUrl})
- Download: ${config.downloadUrl}
- Source: ${config.githubUrl}
- Privacy: the app has no analytics and never uploads screenshots. Text is read on the Mac with Apple's Vision framework. The app contacts GitHub only when you press Check for Updates or install an update.
- Not included: drawing or annotation tools, screen recording, cloud links.
- Contact: ${config.email}

## Guides

${allPages.filter((p) => p.guide).map(line).join("\n")}

## Other pages

${allPages.filter((p) => !p.guide).map(line).join("\n")}
`);
}
