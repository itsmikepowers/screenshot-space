import type { Metadata } from "next";
import Link from "next/link";
import { Footer } from "@/components/footer";
import { Header } from "@/components/header";
import { buttonVariants } from "@/components/ui/button";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Page not found | Screenshot Space", description: "This page does not exist.", robots: { index: false } };

export default function NotFound() {
  return (
    <div className="flex min-h-screen flex-col bg-white">
      <Header />
      <main className="mx-auto flex max-w-2xl flex-1 flex-col items-center justify-center px-6 py-24 text-center">
        <h1 className="mb-6 text-5xl font-semibold tracking-tight text-gray-900 sm:text-6xl">Page not found</h1>
        <p className="mb-10 text-xl text-gray-500">There is nothing at this address. It may have moved, or the link may have a typo.</p>
        <Link href="/" className={cn(buttonVariants({ size: "lg" }), "h-12 rounded-full px-8 text-base font-medium")}>Go to the home page</Link>
      </main>
      <Footer />
    </div>
  );
}
