import { A, Article, DownloadCard, Keys, List, Section, Sources, Steps, Table } from "@/components/article";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("clipboard");

export default function Page() {
  return (
    <Article
      page="clipboard"
      related={["shortcuts", "saved", "search"]}
      lead={<p>Hold <Keys k="⌃" /> along with the usual shortcut. <Keys k="⌃ ⇧ ⌘ 4" /> copies an area you drag over. Then press <Keys k="⌘ V" /> where you want the picture.</p>}
    >
      <Section title="The shortcuts">
        <Table
          head={["What you copy", "Keys"]}
          rows={[
            ["The whole screen", <Keys key="k" k="⌃ ⇧ ⌘ 3" />],
            ["A selected area", <><Keys k="⌃ ⇧ ⌘ 4" />, then drag</>],
            ["One window", <><Keys k="⌃ ⇧ ⌘ 4" />, then <Keys k="Space" />, then click</>],
          ]}
        />
        <p>No file is saved this way. If you copy something else before pasting, the picture is replaced.</p>
      </Section>
      <Section title="Already took it without Control?">
        <p>While the small preview is still in the corner, Control-click it and choose Save to Clipboard.</p>
        <p>If it is already a file, open it in Preview and press <Keys k="⌘ C" />.</p>
      </Section>
      <Section title="Always copy, without holding Control">
        <Steps>
          <li>Press <Keys k="⇧ ⌘ 5" /> and click Options.</li>
          <li>Under “Save to”, choose Clipboard.</li>
        </Steps>
        <p>From then on screenshots are copied and no files are made, until you <A href="/where-are-screenshots-saved-on-mac">choose a folder again</A>.</p>
      </Section>
      <Section title="Paste it on your iPhone or iPad">
        <p>With Universal Clipboard you can copy on the Mac and paste on another Apple device. Both need:</p>
        <List>
          <li>the same Apple Account;</li>
          <li>Wi-Fi, Bluetooth and Handoff turned on;</li>
          <li>to be within about 30 feet (10 meters) of each other.</li>
        </List>
        <p>Paste soon after copying, because the picture stays available only for a short time.</p>
      </Section>
      <Section title="Copy and keep a file at the same time">
        <p>The Mac shortcuts do one or the other. Screenshot Space does both: each capture goes to the clipboard and is also saved as a PNG in its gallery, so an older one is still there when the clipboard has moved on.</p>
      </Section>
      <DownloadCard>
        <p>Tap <Keys k="⌥" /> for the whole screen, or hold it and drag for an area. Then paste. Screenshot Space is free, with no account. <A href="/guide">See how it works</A>.</p>
      </DownloadCard>
      <Sources links={[["Apple: Take a screenshot on Mac", "https://support.apple.com/en-us/102646"], ["Apple: Take screenshots or screen recordings on Mac", "https://support.apple.com/guide/mac-help/take-a-screenshot-mh26782/mac"], ["Apple: Copy and paste between your Mac and other Apple devices", "https://support.apple.com/guide/mac-help/copy-and-paste-between-devices-mchl70368996/mac"]]} />
    </Article>
  );
}
