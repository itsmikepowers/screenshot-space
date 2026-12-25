import type { Metadata } from "next";
import { config } from "./config";

export type Page = { path: string; label: string; title: string; description: string; h1: string; guide?: boolean };

/** Every page of the site. Titles, descriptions, canonical addresses, the footer, the sitemap and llms.txt all come from here. */
export const pages = {
  home: {
    path: "/",
    label: "Home",
    title: "Screenshot Space: free screenshot app for Mac",
    description: "Tap Option for the whole screen, hold it to select an area. Every screenshot is copied, saved in one gallery and searchable by its text. Free and open source.",
    h1: "Screenshots made simple",
  },
  pricing: {
    path: "/pricing",
    label: "Pricing",
    title: "Pricing: Screenshot Space is free",
    description: "Screenshot Space costs $0. No trial, no paid tier, no account and no ads. See what you get, and which Macs it runs on.",
    h1: "Pricing?",
  },
  guide: {
    path: "/guide",
    label: "App guide",
    title: "Screenshot Space guide: shortcuts, search and settings",
    description: "How to install Screenshot Space, what each shortcut does, the two permissions macOS asks about, where files go, and every setting that matters.",
    h1: "Screenshot Space guide",
    guide: true,
  },
  take: {
    path: "/how-to-take-a-screenshot-on-mac",
    label: "Take a screenshot on a Mac",
    title: "How to take a screenshot on a Mac (4 ways)",
    description: "Press Shift-Command-3 for the whole screen, Shift-Command-4 for a part of it, or add the Space bar for one window. Steps, plus timers and delays.",
    h1: "How to take a screenshot on a Mac",
    guide: true,
  },
  shortcuts: {
    path: "/mac-screenshot-shortcuts",
    label: "Mac screenshot shortcuts",
    title: "Mac screenshot shortcuts: the full list",
    description: "Every built-in Mac screenshot shortcut in one table, with the keys that copy instead of save, the keys to hold while you drag, and how to change them.",
    h1: "Mac screenshot shortcuts",
    guide: true,
  },
  saved: {
    path: "/where-are-screenshots-saved-on-mac",
    label: "Where screenshots are saved",
    title: "Where are screenshots saved on a Mac?",
    description: "Mac screenshots go to the desktop unless you change it. Here is how to pick another folder in two clicks, and how to find one that seems lost.",
    h1: "Where are screenshots saved on a Mac?",
    guide: true,
  },
  clipboard: {
    path: "/copy-screenshot-to-clipboard-mac",
    label: "Copy a screenshot to the clipboard",
    title: "How to copy a screenshot to the clipboard on a Mac",
    description: "Hold Control with any Mac screenshot shortcut and the picture goes to the clipboard, not the desktop. Control-Shift-Command-4 copies a selected area.",
    h1: "How to copy a screenshot to the clipboard on a Mac",
    guide: true,
  },
  search: {
    path: "/search-text-in-screenshots-mac",
    label: "Search text in screenshots",
    title: "How to search the text inside screenshots on a Mac",
    description: "Copy text out of one screenshot with Preview, or search the words inside all of them at once with an app that reads text on your Mac.",
    h1: "How to search the text inside screenshots on a Mac",
    guide: true,
  },
  contact: {
    path: "/contact",
    label: "Contact",
    title: "Contact Screenshot Space",
    description: "Email contact@screenshot.space with a question or a problem, or open an issue on GitHub. What to include so a problem can be found quickly.",
    h1: "Contact",
  },
  privacy: {
    path: "/privacy",
    label: "Privacy",
    title: "Privacy: the Screenshot Space app and website",
    description: "The app has no analytics and never uploads your screenshots. This website counts visits without cookies. Here is exactly what each one does.",
    h1: "Privacy",
  },
} satisfies Record<string, Page>;

export type PageKey = keyof typeof pages;
export const allPages: Page[] = Object.values(pages);

/** Title, description, canonical address and share card of one page. */
export function pageMeta(key: PageKey): Metadata {
  const { path, title, description } = pages[key];
  const image = { url: "/og.png", width: 1200, height: 630, alt: "Screenshot Space, a free screenshot app for Mac" };
  return {
    title,
    description,
    alternates: { canonical: path },
    openGraph: { type: "website", siteName: "Screenshot Space", locale: "en_US", url: path, title, description, images: [image] },
    twitter: { card: "summary_large_image", title, description, images: [image.url] },
  };
}

export const absolute = (path: string) => new URL(path, config.siteUrl).href;
