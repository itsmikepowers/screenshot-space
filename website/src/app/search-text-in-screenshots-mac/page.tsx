import { A, Article, DownloadCard, Keys, List, Section, Sources, Steps } from "@/components/article";
import { pageMeta } from "@/lib/pages";

export const metadata = pageMeta("search");

export default function Page() {
  return (
    <Article
      page="search"
      related={["guide", "saved", "take"]}
      lead={<p>For one screenshot, open it in Preview and select the text like in a document. To search many at once, you need an app that reads the text in each picture first. Screenshot Space does that, free and on your Mac.</p>}
    >
      <Section title="Copy the text from one screenshot">
        <Steps>
          <li>Open the screenshot in Preview.</li>
          <li>Move the pointer over the words and drag to select them. If that does not work, choose Tools, then Text Selection.</li>
          <li>Control-click the selection and choose Copy Text. You can also look it up, translate it or search the web for it.</li>
        </Steps>
        <p>Apple calls this Live Text. It is not available in every language or region.</p>
      </Section>
      <Section title="Search all your screenshots by their words">
        <p>File names such as “Screenshot 2026-12-25” say nothing about what is in the picture. Screenshot Space reads the text in every capture so you can find it by what it says:</p>
        <Steps>
          <li>Install <A href="/guide#install">Screenshot Space</A> and take screenshots with it. PNG files you put in its folder are read too.</li>
          <li>Open the app and click Search in the sidebar.</li>
          <li>Type a word you remember, such as a name, an error message or an order number. Matching pictures appear as you type, with the word highlighted in the list view.</li>
          <li>Right-click a result to copy the picture, show it in Finder, or copy all the text that was read from it.</li>
        </Steps>
      </Section>
      <Section title="What it can and cannot find">
        <List>
          <li>It finds the exact letters you type, also in the middle of a word. Capital letters make no difference. File names are searched too.</li>
          <li>It does not correct spelling, and two words are found only if they stand together in that order.</li>
          <li>Small, blurred or handwritten text can be misread. If a word is not found, try another one from the same picture.</li>
          <li>It reads PNG files only, and only those directly in its folder.</li>
        </List>
      </Section>
      <Section title="Is it private?">
        <p>Yes. The text is read by Vision, a part of macOS, on your own Mac. Neither the pictures nor the words are uploaded. In the current version, the text is kept in a small file next to each picture, with the same name and the ending .json.</p>
      </Section>
      <Section title="Before you need it">
        <p>Text can be found only if it is in the picture. When you capture an error or a receipt, include the title or number that you would search for later. <Keys k="⇧ ⌘ 4" /> or a held <Keys k="⌥" /> in Screenshot Space lets you pick the right area.</p>
      </Section>
      <DownloadCard>
        <p>Screenshot Space copies, saves and reads every capture. Tap <Keys k="⌥" /> to take one, then search it by its words. <A href="/guide">See how it works</A>.</p>
      </DownloadCard>
      <Sources links={[["Apple: Interact with text in a photo in Preview", "https://support.apple.com/guide/preview/interact-with-text-in-a-photo-prvw625a5b2c/mac"], ["The app's source code on GitHub", "https://github.com/itsmikepowers/screenshot-space"]]} />
    </Article>
  );
}
