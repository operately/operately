import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

it("keeps typing after a mention selected with Enter at the start of a paragraph", async () => {
  await page.goto("http://127.0.0.1:6006/iframe.html?id=components-richeditor--default&viewMode=story");
  const editor = page.locator('[contenteditable="true"]');
  await editor.pressSequentially("@bob");
  await page.locator('[data-test-id="mention-person-bob-williams"]').waitFor();
  await page.keyboard.press("Enter");

  const mention = editor.locator(".node-mention");
  await mention.waitFor();
  await page.keyboard.type("hello");
  assert.equal(await mention.evaluate((node) => node.nextSibling?.textContent), " hello");
});
