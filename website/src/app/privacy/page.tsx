import { A, Article, List, Section } from "@/components/article";
import { config } from "@/lib/config";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("privacy");

export default function Page() {
  return (
    <Article page="privacy" lead={<p>The app and this website are separate. The app has no analytics and never uploads your screenshots. This website counts visits, without cookies.</p>}>
      <Section title="The app" id="app">
        <List>
          <li>Your screenshots, and the text read from them, stay in a folder on your Mac.</li>
          <li>There is no account, no analytics, no ads and no crash reporting.</li>
          <li>Text is read on your Mac by Apple’s Vision, a part of macOS.</li>
          <li>The app goes online for one thing only: updates. When you click Check for Updates it asks GitHub for the newest version, and it downloads that version if you choose to install it. GitHub then sees your IP address, as with any download.</li>
        </List>
        <p>You can check this in the <A href={config.githubUrl}>source code</A>.</p>
      </Section>
      <Section title="What this website counts" id="website">
        <List>
          <li>Which pages are opened, when they are left and how far down they were read.</li>
          <li>Clicks on links to other sites, including the download button: the address of the link, without anything after a question mark.</li>
          <li>The site or campaign that sent you here, and your browser, device type, screen size, language and time zone. That includes the user agent, the line of text in which your browser gives its name, version and system.</li>
          <li>Your approximate location: country, region and city. Also whether you are connected through a cloud or hosting company, which helps us tell automated visits from people.</li>
        </List>
      </Section>
      <Section title="What this website does not do">
        <List>
          <li>It does not set cookies or store an ID in your browser.</li>
          <li>It does not store your IP address or your exact location.</li>
          <li>It does not record your screen, show ads or build a profile of you.</li>
        </List>
      </Section>
      <Section title="Who handles the counts">
        <p>They go to <A href="https://posthog.com/privacy">PostHog</A>, an analytics company, and are kept in the United States. To count visitors without cookies, PostHog’s servers turn your IP address, browser details, this site’s address and the date into a code. It changes every day, so it cannot link one day’s visit to the next. The IP address is not saved with the counts.</p>
        <p>This site runs on <A href="https://www.cloudflare.com/privacypolicy/">Cloudflare</A>, which handles your IP address to deliver pages and block attacks. It also estimates the approximate location. Cloudflare may count page views and loading speed for us too, without cookies.</p>
        <p>The download comes from GitHub, which has its own <A href="https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement">privacy statement</A>.</p>
      </Section>
      <Section title="Turn it off">
        <p>Use a content blocker, or block <code>us.i.posthog.com</code> and <code>static.cloudflareinsights.com</code>. The site works the same without them.</p>
      </Section>
      <Section title="Email">
        <p>If you write to <A href={`mailto:${config.email}`}>{config.email}</A>, we see your address and use it only to answer you. Questions about privacy are welcome there too.</p>
      </Section>
    </Article>
  );
}
