import Image from "next/image";
import Link from "next/link";
import { config } from "@/lib/config";
import { allPages, pages } from "@/lib/pages";

const linkStyle = "text-sm text-gray-400 hover:text-black";

export function Footer() {
  return (
    <footer className="mt-auto border-t border-gray-100 px-4 py-6 sm:px-6 sm:py-8">
      <div className="mx-auto max-w-5xl">
        <nav aria-label="Guides" className="mb-6 flex flex-wrap gap-x-6 gap-y-2">
          {allPages.filter((p) => p.guide).map((p) => (
            <Link key={p.path} href={p.path} className={linkStyle}>{p.label}</Link>
          ))}
        </nav>
        <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-center gap-2">
            <Image
              src="/icon-256.png"
              alt=""
              width={20}
              height={20}
              className="opacity-40"
            />
            <span className="text-sm text-gray-400">screenshot.space</span>
          </div>
          <div className="flex flex-wrap items-center gap-x-6 gap-y-2">
            <a
              href={config.githubUrl}
              target="_blank"
              rel="noopener noreferrer"
              className={linkStyle}
            >
              GitHub
            </a>
            {[pages.pricing, pages.contact, pages.privacy].map((p) => (
              <Link key={p.path} href={p.path} className={linkStyle}>{p.label}</Link>
            ))}
            <span className="text-sm text-gray-400">
              © {new Date().getFullYear()} screenshot.space
            </span>
          </div>
        </div>
      </div>
    </footer>
  );
}
