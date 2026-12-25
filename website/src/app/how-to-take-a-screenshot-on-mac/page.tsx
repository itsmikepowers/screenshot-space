import { A, Article, DownloadCard, Keys, List, Section, Sources, Steps } from "@/components/article";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("take");

export default function Page() {
  return (
    <Article
      page="take"
      related={["shortcuts", "clipboard", "saved"]}
      lead={<p>Press <Keys k="⇧ ⌘ 3" /> for the whole screen or <Keys k="⇧ ⌘ 4" /> to drag over a part of it. The picture is saved to your desktop as a PNG file.</p>}
    >
      <Section title="The whole screen">
        <Steps>
          <li>Press <Keys k="⇧ ⌘ 3" /> together.</li>
          <li>A small preview appears in the corner. Click it to crop or mark up the picture, or leave it alone.</li>
          <li>When the preview goes away, the file is on your desktop.</li>
        </Steps>
      </Section>
      <Section title="Part of the screen">
        <Steps>
          <li>Press <Keys k="⇧ ⌘ 4" />. The pointer turns into a crosshair.</li>
          <li>Drag over the area you want. Keep the mouse button down and hold <Keys k="Space" /> to move the whole selection.</li>
          <li>Let go to take the picture, or press <Keys k="Esc" /> to cancel.</li>
        </Steps>
      </Section>
      <Section title="One window or a menu">
        <Steps>
          <li>Open the window or menu.</li>
          <li>Press <Keys k="⇧ ⌘ 4" />, then press <Keys k="Space" />. The pointer turns into a camera.</li>
          <li>Click the window. Hold <Keys k="⌥" /> as you click to leave out the shadow around it.</li>
        </Steps>
      </Section>
      <Section title="With a delay, or with buttons">
        <p>Press <Keys k="⇧ ⌘ 5" /> to open the Screenshot app. It has buttons for the screen, a window, a selected area and screen recordings, so there is nothing to remember. Its Options menu can also:</p>
        <List>
          <li>wait a few seconds before the capture, which helps when you need to open something first;</li>
          <li>save somewhere other than <A href="/where-are-screenshots-saved-on-mac">the desktop</A>;</li>
          <li>show or hide the mouse pointer and the preview in the corner;</li>
          <li>remember the last area you selected.</li>
        </List>
        <p>The Screenshot app is part of macOS Mojave 10.14 and later. You can also find it in Applications, in the Utilities folder.</p>
      </Section>
      <Section title="If it does not work">
        <List>
          <li><strong>The window stays blank or cannot be captured.</strong> Some apps, such as Apple TV, may not allow pictures of their windows.</li>
          <li><strong>Nothing happens.</strong> The shortcut may be turned off or changed. Look in System Settings, Keyboard, Keyboard Shortcuts, Screenshots.</li>
          <li><strong>There is no file.</strong> You may have held Control, which <A href="/copy-screenshot-to-clipboard-mac">copies the picture</A> instead. Try pasting it.</li>
        </List>
      </Section>
      <DownloadCard>
        <p>Screenshot Space is our free Mac app. Tap <Keys k="⌥" /> for the whole screen, or hold it and drag for an area. Each picture is copied and saved in a gallery. <A href="/guide">See how it works</A>.</p>
      </DownloadCard>
      <Sources links={[["Apple: Take a screenshot on Mac", "https://support.apple.com/en-us/102646"], ["Apple: Take screenshots or screen recordings on Mac", "https://support.apple.com/guide/mac-help/take-a-screenshot-mh26782/mac"]]} />
    </Article>
  );
}
