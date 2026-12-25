import { A, Article, DownloadCard, Keys, List, Section, Sources, Steps } from "@/components/article";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("saved");

export default function Page() {
  return (
    <Article
      page="saved"
      related={["take", "clipboard", "search"]}
      lead={<p>On the desktop, unless you chose another place. File names start with “Screenshot”, followed by the date and time.</p>}
    >
      <Section title="Save screenshots somewhere else">
        <Steps>
          <li>Press <Keys k="⇧ ⌘ 5" /> to open the Screenshot app.</li>
          <li>Click Options.</li>
          <li>Under “Save to”, pick one of the places listed, or choose Other Location to pick any folder.</li>
        </Steps>
        <p>Do this once. The shortcuts <Keys k="⇧ ⌘ 3" /> and <Keys k="⇧ ⌘ 4" /> use the new place too. A folder of its own, such as Screenshots inside Pictures, keeps the desktop clear.</p>
      </Section>
      <Section title="Find a screenshot that seems lost">
        <List>
          <li><strong>Check the setting.</strong> Press <Keys k="⇧ ⌘ 5" /> and click Options. The tick under “Save to” shows where new files go.</li>
          <li><strong>Wait for the preview.</strong> While the small picture sits in the corner, the file has not been saved yet. Swipe it to the right to save it now.</li>
          <li><strong>Try pasting.</strong> If you held Control, the picture went to the <A href="/copy-screenshot-to-clipboard-mac">clipboard</A> and there is no file. Press <Keys k="⌘ V" /> in a note or message.</li>
          <li><strong>Search by name.</strong> Press <Keys k="⌘ Space" /> and type “Screenshot”. Older versions of macOS wrote it as two words, “Screen Shot”.</li>
        </List>
      </Section>
      <Section title="Put a single screenshot elsewhere">
        <p>Drag the preview from the corner straight into a folder, an email or a document. To copy it instead, Control-click the preview and choose Save to Clipboard.</p>
      </Section>
      <Section title="What kind of file it is">
        <p>Screenshots are PNG files and screen recordings are MOV files. On supported Macs with macOS Tahoe 26 or later, the Options menu also offers HDR, which saves a HEIF file. Keep SDR if the picture has to open everywhere.</p>
      </Section>
      <Section title="Where Screenshot Space saves">
        <p>Our own app does not use the desktop. It keeps its pictures in a folder called ScreenshotSpace, inside Pictures. You can choose another folder in the app, under Settings.</p>
      </Section>
      <DownloadCard>
        <p>Screenshot Space is a free Mac app that keeps every capture in one gallery and copies it to the clipboard at the same time. Tap <Keys k="⌥" /> to take one. <A href="/guide">See how it works</A>.</p>
      </DownloadCard>
      <Sources links={[["Apple: Take a screenshot on Mac", "https://support.apple.com/en-us/102646"], ["Apple: Take screenshots or screen recordings on Mac", "https://support.apple.com/guide/mac-help/take-a-screenshot-mh26782/mac"]]} />
    </Article>
  );
}
