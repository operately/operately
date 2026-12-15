import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

test("opening a comment at the bottom of a long page brings the editor and its actions into view", async () => {
  await page.setViewportSize({ width: 1280, height: 720 });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-taskpage--long-content");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);

  const trigger = page.locator('[data-test-id="add-comment"]');
  await trigger.evaluate((element) => element.scrollIntoView({ block: "end" }));
  await trigger.click();

  const composer = page.locator('[data-test-id="new-comment-form"]');
  await composer.locator('[contenteditable="true"]:focus').waitFor();
  const visible = await composer.evaluate(
    (element) =>
      new Promise<boolean>((resolve) => {
        const observer = new IntersectionObserver(([entry]) => {
          observer.disconnect();
          // Chromium can round the scroll position to a whole pixel.
          resolve(!!entry && entry.boundingClientRect.height - entry.intersectionRect.height <= 1);
        });
        observer.observe(element);
      }),
  );
  assert.ok(visible, "The full composer should be in view without scrolling again");
});

test("the collapsed paperclip inserts an attachment and blocks posting until upload finishes", async () => {
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-taskpage--minimal-task");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  const chooser = page.waitForEvent("filechooser");
  await page.locator('[data-test-id="attach-comment-file"]').click();
  await (await chooser).setFiles({ name: "notes.txt", mimeType: "text/plain", buffer: Buffer.from("Notes") });

  const composer = page.locator('[data-test-id="new-comment-form"]');
  await composer.locator(".blob-container").waitFor();
  const post = composer.locator('[data-test-id="post-comment"]');
  assert.ok(await post.isDisabled());
  await composer.locator('[data-test-id="post-comment"]:enabled').waitFor();
  assert.equal(await composer.locator(".blob-container").count(), 1);
});

test("only consecutive comments have a divider aligned with their text", async () => {
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "components-commentsection--conversation");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);

  const rows = page.locator("[data-comment-row]");
  await rows.nth(2).waitFor();
  const dividers = await rows.evaluateAll((elements) =>
    elements.map((row) => {
      const line = getComputedStyle(row, "::before");
      return [line.borderTopWidth, line.insetInlineStart];
    }),
  );
  assert.equal(dividers[0]?.[0], "0px");
  assert.equal(dividers[1]?.[0], "1px");
  assert.equal(dividers[1]?.[1], "44px");
  assert.equal(dividers[2]?.[0], "0px");
});
