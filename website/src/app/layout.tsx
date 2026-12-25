import type { Metadata } from "next";
import { Roboto_Mono } from "next/font/google";
import { PageViews } from "@/components/page-views";
import { config } from "@/lib/config";
import "./globals.css";

const robotoMono = Roboto_Mono({
  variable: "--font-sans",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  // titles, descriptions and canonical addresses are set by each page, from src/lib/pages.ts
  metadataBase: new URL(config.siteUrl),
  applicationName: "Screenshot Space",
  icons: { apple: "/apple-touch-icon.png" },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="en"
      className={`${robotoMono.variable} h-full antialiased`}
    >
      <body className="min-h-full flex flex-col">
        {children}
        <PageViews />
        <script type="module" async src="/analytics.js" />
      </body>
    </html>
  );
}
