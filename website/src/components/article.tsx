import Link from "next/link";
import { HiOutlineDownload } from "react-icons/hi";
import { Footer } from "@/components/footer";
import { Header } from "@/components/header";
import { JsonLd } from "@/components/json-ld";
import { buttonVariants } from "@/components/ui/button";
import { config } from "@/lib/config";
import { absolute, pages, type Page, type PageKey } from "@/lib/pages";
import { cn } from "@/lib/utils";

const linkStyle = "text-gray-900 underline decoration-gray-300 underline-offset-4 hover:decoration-gray-900";

/** A link inside running text: to another page of the site, or out of it. */
export function A({ href, children }: { href: string; children: React.ReactNode }) {
  if (href.startsWith("/")) return <Link href={href} className={linkStyle}>{children}</Link>;
  if (href.startsWith("mailto:")) return <a href={href} className={linkStyle}>{children}</a>;
  return <a href={href} target="_blank" rel="noopener noreferrer" className={linkStyle}>{children}</a>;
}

/** A key combination, such as <Keys k="⌃ ⇧ ⌘ 3" />. Screen readers and copied text get the key names. */
const NAMES: Record<string, string> = { "⌃": "Control", "⇧": "Shift", "⌥": "Option", "⌘": "Command" };
export function Keys({ k }: { k: string }) {
  const keys = k.split(" ");
  return (
    <span>
      {keys.map((key, i) => (
        <kbd key={key} className={cn(i < keys.length - 1 && "mr-1", "inline-block rounded-lg border border-gray-300 bg-gradient-to-b from-gray-50 to-gray-100 px-2 py-0.5 text-sm font-medium whitespace-nowrap text-gray-900 shadow-sm")}>
          {NAMES[key] ? <><span aria-hidden="true">{key} </span>{NAMES[key]}</> : key}
        </kbd>
      ))}
    </span>
  );
}

export function Section({ title, id, children }: { title: string; id?: string; children: React.ReactNode }) {
  return (
    <section id={id} className="mt-14 scroll-mt-28">
      <h2 className="mb-4 text-2xl font-semibold tracking-tight text-gray-900 sm:text-3xl">{title}</h2>
      <div className="space-y-4">{children}</div>
    </section>
  );
}

export function Steps({ children }: { children: React.ReactNode }) {
  return <ol className="list-decimal space-y-3 pl-6 marker:text-gray-400">{children}</ol>;
}

export function List({ children }: { children: React.ReactNode }) {
  return <ul className="list-disc space-y-2 pl-6 marker:text-gray-300">{children}</ul>;
}

export function Table({ head, rows }: { head: string[]; rows: React.ReactNode[][] }) {
  return (
    <div className="overflow-x-auto rounded-2xl border border-gray-200/60 bg-white shadow-sm">
      <table className="w-full text-left text-base">
        <thead className="bg-[#f5f5f7] text-sm text-gray-500">
          <tr>{head.map((h) => <th key={h} scope="col" className="px-4 py-3 font-medium sm:px-5">{h}</th>)}</tr>
        </thead>
        <tbody className="divide-y divide-gray-100">
          {rows.map((row, i) => (
            <tr key={i} className="align-top">{row.map((cell, j) => <td key={j} className="px-4 py-3.5 sm:px-5">{cell}</td>)}</tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export function DownloadCard({ children }: { children: React.ReactNode }) {
  return (
    <aside className="mt-16 rounded-3xl border border-gray-200/60 bg-gradient-to-br from-gray-50 to-gray-100/50 p-6 sm:p-8">
      <h2 className="mb-2 text-xl font-semibold text-gray-900">Or do it with one key</h2>
      <div className="text-gray-500">{children}</div>
      <div className="mt-6 flex flex-wrap items-center gap-x-5 gap-y-3">
        <a href={config.downloadUrl} className={cn(buttonVariants({ size: "lg" }), "h-11 rounded-full px-6 text-base font-medium")}>
          <HiOutlineDownload className="mr-2 h-5 w-5" />
          Download for Mac
        </a>
        <span className="text-sm text-gray-500">Free · macOS 13+ · Apple silicon</span>
      </div>
    </aside>
  );
}

export function Sources({ links }: { links: [string, string][] }) {
  return (
    <section className="mt-12 text-sm text-gray-500">
      <h2 className="mb-2 font-semibold text-gray-700">Sources</h2>
      <ul className="space-y-1">{links.map(([label, href]) => <li key={href}><A href={href}>{label}</A></li>)}</ul>
    </section>
  );
}

/** The frame of every text page: header, title, text, links to related pages, footer, and structured data. */
export function Article({ page, lead, related = [], children }: { page: PageKey; lead: React.ReactNode; related?: PageKey[]; children: React.ReactNode }) {
  const p: Page = pages[page];
  const crumbs = [pages.home, p];
  return (
    <div className="min-h-screen bg-white">
      <JsonLd
        data={{
          "@context": "https://schema.org",
          "@graph": [
            { "@type": p.guide ? "TechArticle" : "WebPage", name: p.title, headline: p.h1, description: p.description, url: absolute(p.path), image: absolute("/og.png"), inLanguage: "en", publisher: { "@type": "Organization", name: "Screenshot Space", url: absolute("/") } },
            { "@type": "BreadcrumbList", itemListElement: crumbs.map((c, i) => ({ "@type": "ListItem", position: i + 1, name: c.label, item: absolute(c.path) })) },
          ],
        }}
      />
      <Header />
      <main className="mx-auto max-w-3xl px-6 py-16 text-base leading-relaxed text-gray-600 sm:py-24 sm:text-lg sm:leading-relaxed">
        <h1 className="text-4xl leading-tight font-semibold tracking-tight text-gray-900 sm:text-5xl sm:leading-tight">{p.h1}</h1>
        <div className="mt-6 space-y-4 text-lg text-gray-500 sm:text-xl">{lead}</div>
        {children}
        {related.length > 0 && (
          <nav aria-label="Related guides" className="mt-14 border-t border-gray-200 pt-8">
            <h2 className="mb-3 text-lg font-semibold text-gray-900">Related guides</h2>
            <ul className="space-y-2">{related.map((key) => <li key={key}><A href={pages[key].path}>{pages[key].label}</A></li>)}</ul>
          </nav>
        )}
      </main>
      <Footer />
    </div>
  );
}
