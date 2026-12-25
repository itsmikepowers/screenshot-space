import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Every page is a plain file in out/, served by the Cloudflare Worker in worker/
  output: "export",
  images: { unoptimized: true },
};

export default nextConfig;
