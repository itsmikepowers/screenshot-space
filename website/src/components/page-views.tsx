"use client";

import { usePathname } from "next/navigation";
import { useEffect } from "react";

/** Tells public/analytics.js that Next.js changed page without a reload. */
export function PageViews() {
  const pathname = usePathname();
  useEffect(() => {
    window.dispatchEvent(new Event("screenshot-space:page"));
  }, [pathname]);
  return null;
}
