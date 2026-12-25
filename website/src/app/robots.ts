import type { MetadataRoute } from "next";
import { config } from "@/lib/config";

export const dynamic = "force-static";

/** Search engines and AI assistants may read everything. The AI bots are named so the answer is clear. */
const AI = ["GPTBot", "OAI-SearchBot", "ChatGPT-User", "ClaudeBot", "Claude-SearchBot", "Claude-User", "PerplexityBot", "Perplexity-User", "Google-Extended", "Applebot-Extended", "CCBot"];

export default function robots(): MetadataRoute.Robots {
  return {
    rules: [{ userAgent: "*", allow: "/" }, { userAgent: AI, allow: "/" }],
    sitemap: `${config.siteUrl}/sitemap.xml`,
  };
}
