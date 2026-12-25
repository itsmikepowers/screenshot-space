import { A, Article, DownloadCard, Keys, List, Section, Sources, Steps, Table } from "@/components/article";
import { config } from "@/lib/config";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("guide");

export default function Page() {
  return (
    <Article
      page="guide"
      related={["search", "shortcuts", "clipboard"]}
      lead={<p>Screenshot Space puts screenshots on one key, copies each one to the clipboard and keeps them all in a gallery you can search. This guide covers version {config.appVersion}, the one you download here.</p>}
    >
      <Section title="Install it" id="install">
        <p>You need macOS 13 or later on a Mac with Apple silicon. It does not run on Intel Macs. To check yours, open the Apple menu and choose About This Mac.</p>
        <Steps>
          <li><A href={config.downloadUrl}>Download the app</A> (about 3 MB) and open the DMG file.</li>
          <li>Drag Screenshot Space to Applications, then open it from there.</li>
          <li>Click Grant Access and turn on Screenshot Space under Accessibility in System Settings.</li>
        </Steps>
        <p>The app is signed and notarized by Apple. If the shortcuts do nothing after you grant access, quit the app and open it again.</p>
      </Section>
      <Section title="Shortcuts" id="shortcuts">
        <Table
          head={["Do this", "To get this"]}
          rows={[
            [<>Tap <Keys k="⌥" /></>, "The whole screen"],
            [<>Hold <Keys k="⌥" /> for about 0.35 seconds, then drag</>, "The area you select"],
            [<>Tap <Keys k="Fn" /></>, "The same area as last time. This one is off until you turn it on."],
          ]}
        />
        <p>Every capture is copied to the clipboard and saved as a PNG file. Press <Keys k="⌘ V" /> to paste it.</p>
        <p>To capture the same spot again and again, such as a chart or a video frame, open Shortcuts in the app, turn on Region Screenshot and click Define Region.</p>
        <p>Each capture can use any mix of Control, Shift, Option, Command and Fn, as a tap or a hold. The hold time can be set from 0.1 to 1 second. If you type special characters with Option, pick another key here, because the app reacts to the Option key itself.</p>
      </Section>
      <Section title="The gallery">
        <p>Open it from the menu bar or the Dock. It shows every screenshot as a grid or a list.</p>
        <Table
          head={["Do this", "What happens"]}
          rows={[
            ["Double-click", "Opens the picture in its own window"],
            ["Drag to another app", "Drops a copy of the file there"],
            [<Keys key="k" k="⌘ A" />, "Selects all"],
            [<Keys key="k" k="⌘ C" />, "Copies what is selected"],
            [<Keys key="k" k="Delete" />, "Deletes what is selected, after asking. This is permanent: files do not go to the Trash."],
            [<Keys key="k" k="Esc" />, "Clears the selection"],
          ]}
        />
        <p>The menu bar icon also lists your five latest screenshots. Click one to copy it.</p>
      </Section>
      <Section title="Search">
        <p>Click Search and type a word that was on the screen. The app reads the text in each capture on your Mac. <A href="/search-text-in-screenshots-mac">What search can and cannot find</A>.</p>
      </Section>
      <Section title="Permissions" id="permissions">
        <List>
          <li><strong>Accessibility</strong> lets the app notice the Option key while you work in other apps. Without it the shortcuts do not work.</li>
          <li><strong>Screen Recording</strong> is needed only for repeating a saved area.</li>
        </List>
        <p>Both are in System Settings, under Privacy & Security. You can turn them off there at any time.</p>
      </Section>
      <Section title="Files and settings">
        <List>
          <li>Pictures are saved in Pictures, in a folder called ScreenshotSpace. Choose another folder under Settings.</li>
          <li>Next to each picture is a small .json file with the text read from it.</li>
          <li>Settings also has switches for the menu bar icon, the Dock icon and opening at login.</li>
          <li>Updates are never installed on their own. Click Check for Updates under Settings when you want one.</li>
        </List>
      </Section>
      <Section title="What it does not do">
        <p>It has no drawing or annotation tools, no screen recording and no links for sharing. For arrows or cropping, open the picture in Preview, which comes with your Mac.</p>
      </Section>
      <Section title="If a capture does not appear">
        <List>
          <li>Check under Settings that Accessibility says Granted.</li>
          <li>Screenshot Space uses the Mac’s own copy shortcuts, <Keys k="⌃ ⇧ ⌘ 3" /> and <Keys k="⌃ ⇧ ⌘ 4" />. If you turned those off or changed them, turn them back on in System Settings, Keyboard, Keyboard Shortcuts, Screenshots.</li>
          <li>Still stuck? <A href="/contact">Tell us what happens</A>.</li>
        </List>
      </Section>
      <Section title="Open source">
        <p>The app is free under the <A href={config.licenseUrl}>MIT license</A>. The <A href={config.githubUrl}>source code is on GitHub</A>, where you can read it, change it and build it yourself. The code there can be ahead of the version you download.</p>
      </Section>
      <DownloadCard>
        <p>Tap <Keys k="⌥" />, paste, done. No account and no trial. <A href="/privacy">What the app and this site record</A>.</p>
      </DownloadCard>
      <Sources links={[["Screenshot Space source code", config.githubUrl], ["Apple: Allow accessibility apps to access your Mac", "https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac"], ["Apple: Control access to screen recording on Mac", "https://support.apple.com/guide/mac-help/control-access-to-screen-recording-on-mac-mchld6aa7d23/mac"]]} />
    </Article>
  );
}
