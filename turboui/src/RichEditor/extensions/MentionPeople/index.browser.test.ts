import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

it("keeps typing after a mention selected with Enter at the start of a paragraph", async () => {
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "components-richeditor--default");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);

  const editor = page.locator('[contenteditable="true"]');
  await editor.pressSequentially("@bob");
  await page.locator('[data-test-id="mention-person-bob-williams"]').waitFor();
  await page.keyboard.press("Enter");

  const mention = editor.locator(".node-mention");
  await mention.waitFor();
  await page.keyboard.type("hello");
  assert.equal(await mention.evaluate((node) => node.nextSibling?.textContent), " hello");
});
