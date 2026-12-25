import { Header } from "@/components/header";
import { Footer } from "@/components/footer";
import { JsonLd } from "@/components/json-ld";
import { config } from "@/lib/config";
import { absolute, pageMeta, pages } from "@/lib/pages";
import { Hero, Features, HowItWorks, CTA } from "@/components/landing";

export const metadata = pageMeta("home");

/** Only facts that can be checked in the app or its download. */
const app = {
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  name: "Screenshot Space",
  description: pages.home.description,
  url: absolute("/"),
  image: absolute("/icon.png"),
  applicationCategory: "UtilitiesApplication",
  operatingSystem: "macOS 13 or later",
  processorRequirements: "Apple silicon",
  softwareVersion: config.appVersion,
  downloadUrl: config.downloadUrl,
  license: config.licenseUrl,
  isAccessibleForFree: true,
  offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
};

export default function Home() {
  return (
    <div className="min-h-screen bg-[#fbfbfd]">
      <JsonLd data={app} />
      <Header />
      <Hero />
      <Features />
      <HowItWorks />
      <CTA />
      <Footer />
    </div>
  );
}
