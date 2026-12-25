import { A, Article, DownloadCard, Keys, List, Section, Sources, Steps, Table } from "@/components/article";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("shortcuts");

export default function Page() {
  return (
    <Article
      page="shortcuts"
      related={["take", "clipboard", "guide"]}
      lead={<p>The three to remember are <Keys k="⇧ ⌘ 3" /> for the screen, <Keys k="⇧ ⌘ 4" /> for an area and <Keys k="⇧ ⌘ 5" /> for everything else.</p>}
    >
      <Section title="Save a file to the desktop">
        <Table
          head={["What you capture", "Keys"]}
          rows={[
            ["The whole screen", <Keys key="k" k="⇧ ⌘ 3" />],
            ["A selected area", <><Keys k="⇧ ⌘ 4" />, then drag</>],
            ["A window or the menu bar", <><Keys k="⇧ ⌘ 4" />, then <Keys k="Space" />, then click</>],
            ["An open menu", <>Open the menu, press <Keys k="⇧ ⌘ 4" />, then drag over it</>],
            ["Anything, with options and recording", <Keys key="k" k="⇧ ⌘ 5" />],
            ["The Touch Bar, on a Mac that has one", <Keys key="k" k="⇧ ⌘ 6" />],
          ]}
        />
      </Section>
      <Section title="Copy instead of saving">
        <p>Add <Keys k="⌃" /> to any of them. The picture goes to the clipboard and no file is made.</p>
        <Table
          head={["What you copy", "Keys"]}
          rows={[
            ["The whole screen", <Keys key="k" k="⌃ ⇧ ⌘ 3" />],
            ["A selected area", <><Keys k="⌃ ⇧ ⌘ 4" />, then drag</>],
            ["A window", <><Keys k="⌃ ⇧ ⌘ 4" />, then <Keys k="Space" />, then click</>],
          ]}
        />
        <p>More on this in <A href="/copy-screenshot-to-clipboard-mac">how to copy a screenshot to the clipboard</A>.</p>
      </Section>
      <Section title="Keys to hold while you select">
        <Table
          head={["Key", "What it does"]}
          rows={[
            [<Keys key="k" k="Space" />, "While dragging: moves the whole selection. Before dragging: switches to capturing a window."],
            [<Keys key="k" k="⌥" />, "While clicking a window: leaves out its shadow."],
            [<Keys key="k" k="Esc" />, "Cancels."],
          ]}
        />
      </Section>
      <Section title="Change or turn off a shortcut">
        <Steps>
          <li>Open the Apple menu and choose System Settings.</li>
          <li>Click Keyboard, then Keyboard Shortcuts, then Screenshots.</li>
          <li>Double-click the keys next to a shortcut and press the new ones. To turn a shortcut off, clear its checkbox.</li>
        </Steps>
        <p>Restore Defaults, at the bottom left, brings the original keys back.</p>
      </Section>
      <Section title="Good to know">
        <List>
          <li>In macOS 27 with Siri AI turned on, Apple lists <Keys k="⇧ ⌘ 6" /> as the way to ask Siri about a part of the screen.</li>
          <li><Keys k="⇧ ⌘ 5" /> needs macOS Mojave 10.14 or later.</li>
        </List>
      </Section>
      <DownloadCard>
        <p>Screenshot Space, our free Mac app, puts the two most common captures on one key: tap <Keys k="⌥" /> for the screen, hold it for an area. The Mac shortcuts above keep working next to it. <A href="/guide#shortcuts">See its shortcuts</A>.</p>
      </DownloadCard>
      <Sources links={[["Apple: Take screenshots or screen recordings on Mac", "https://support.apple.com/guide/mac-help/take-a-screenshot-mh26782/mac"], ["Apple: Take a screenshot on Mac", "https://support.apple.com/en-us/102646"], ["Apple: Mac keyboard shortcuts", "https://support.apple.com/en-us/102650"], ["Apple: Use macOS keyboard shortcuts", "https://support.apple.com/guide/mac-help/use-keyboard-shortcuts-mchlp2262/mac"]]} />
    </Article>
  );
}
