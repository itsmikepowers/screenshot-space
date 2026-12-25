import { A, Article, List, Section } from "@/components/article";
import { config } from "@/lib/config";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("contact");

export default function Page() {
  return (
    <Article page="contact" lead={<p>Email <A href={`mailto:${config.email}`}>{config.email}</A> with questions, problems or ideas about the app or this site.</p>}>
      <Section title="Something is not working">
        <p>The <A href="/guide">app guide</A> covers the usual causes. If it does not help, please include:</p>
        <List>
          <li>your macOS version and Mac model, from About This Mac in the Apple menu;</li>
          <li>the app version, shown under Settings in Screenshot Space;</li>
          <li>what you pressed, what you expected and what happened.</li>
        </List>
      </Section>
      <Section title="Prefer GitHub?">
        <p>You can also <A href={config.issuesUrl}>open an issue on GitHub</A>. Issues are public, so leave out anything private, and check your screenshots before you attach them.</p>
      </Section>
    </Article>
  );
}
