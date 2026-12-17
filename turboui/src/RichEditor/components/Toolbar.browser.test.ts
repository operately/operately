import assert from "node:assert/strict";
import type { Locator, Page } from "playwright";

declare const page: Page;

describe("Rich editor toolbar in a browser", () => {
  beforeAll(async () => {
    // Check-in stories restore local drafts; keep each navigation independent.
    await page.addInitScript(() => window.localStorage.clear());
  });

  test("identifies formatting tools on hover and dismisses the tooltip after leaving", async () => {
    await openEditorStory("components-richeditor--default", 1280);
    const editor = page.locator('[contenteditable="true"]');
    const explain = async (name: string) => {
      await page.getByRole("button", { name, exact: true }).hover();
      await visibleTooltip(name).waitFor({ state: "visible", timeout: 3000 });
      assert.equal(await page.locator('[data-radix-popper-content-wrapper] [data-state$="-open"]').count(), 1);
      await page.mouse.move(0, 0);
      await visibleTooltip(name).waitFor({ state: "hidden", timeout: 3000 });
    };

    for (const name of ["Undo", "Redo"]) {
      assert.equal(await page.getByRole("button", { name, exact: true }).isDisabled(), true);
      await explain(name);
    }

    await editor.fill("Selected text");
    await editor.press("ControlOrMeta+a");
    const initialContent = await editor.innerHTML();
    const initialSelection = await page.evaluate(() => window.getSelection()?.toString());

    for (const name of ["Code Block", "Table", "Heading", "Highlight", "Markdown shortcuts"]) await explain(name);

    assert.equal(await editor.innerHTML(), initialContent, "Hovering must not edit the document");
    assert.equal(
      await page.evaluate(() => window.getSelection()?.toString()),
      initialSelection,
      "Hovering must not change the selection",
    );
  });

  test("keeps popover tooltips hidden while their popovers are open", async () => {
    await openEditorStory("components-richeditor--default", 1280);

    for (const name of ["Highlight", "Heading", "Markdown shortcuts"]) {
      const trigger = page.getByRole("button", { name, exact: true });
      await trigger.hover();
      await visibleTooltip(name).waitFor({ state: "visible", timeout: 3000 });
      await trigger.click();
      await visibleTooltip(name).waitFor({ state: "hidden", timeout: 3000 });
      await page.keyboard.press("Escape");
    }
  });

  test("explains compact overflow without interfering with its controls", async () => {
    await openEditorStory("components-richeditor--compact-headings", 1280);
    const overflow = page.getByRole("button", { name: "More formatting options" });
    await overflow.hover();
    await visibleTooltip("More formatting options").waitFor({ state: "visible", timeout: 3000 });
    await overflow.click();
    await visibleTooltip("More formatting options").waitFor({ state: "hidden", timeout: 3000 });
    await page.getByRole("dialog").getByRole("button", { name: "Highlight" }).hover();
    await visibleTooltip("Highlight").waitFor({ state: "visible", timeout: 3000 });
  });

  test("keeps a 625px comment toolbar on one row and applies a heading to the selected paragraph", async () => {
    await openStory("components-commentsection--empty", 1280);
    await page.locator('[data-test-id="add-comment"]').click();
    const composer = page.locator('[data-test-id="new-comment-form"]');
    const toolbar = composer.locator('[data-test-id="rich-editor-toolbar"]');
    await toolbar.locator("..").evaluate((element) => (element.style.width = "625px"));
    const editor = composer.locator('[contenteditable="true"]');
    await assertToolbarFits(toolbar, editor);
    assert.equal(await controlRowCount(toolbar.locator("button")), 1);

    await editor.fill("First paragraph");
    await toolbar.getByRole("button", { name: "Markdown shortcuts" }).click();
    await page.getByRole("dialog", { name: "Markdown shortcuts" }).waitFor();
    await page.keyboard.press("Escape");
    await page.getByRole("dialog").waitFor({ state: "hidden" });
    assert.equal(await editor.textContent(), "First paragraph");
    await editor.press("Enter");
    await page.keyboard.type("Selected paragraph");
    await editor.press("Shift+Home");
    await toolbar.getByRole("button", { name: "Heading", exact: true }).click();
    await page.getByRole("menuitem", { name: "Heading 3" }).click();
    assert.equal(await editor.locator("h3").textContent(), "Selected paragraph");
    assert.equal(await editor.locator("p").first().textContent(), "First paragraph");
  });

  test("moves trailing tools into More on a 460px desktop comment toolbar", async () => {
    await openStory("components-commentsection--empty", 1280);
    await page.locator('[data-test-id="add-comment"]').click();
    const composer = page.locator('[data-test-id="new-comment-form"]');
    const toolbar = composer.locator('[data-test-id="rich-editor-toolbar"]');
    const editor = composer.locator('[contenteditable="true"]');
    const more = toolbar.locator('[data-test-id="rich-editor-overflow"]');
    await editor.fill("Selected paragraph");
    await editor.press("ControlOrMeta+a");
    await toolbar.locator("..").evaluate((element) => (element.style.width = "460px"));
    await more.waitFor();

    await assertToolbarFits(toolbar, editor);
    assert.equal(await controlRowCount(toolbar.locator("button")), 1);
    assert.equal(await toolbar.locator("button").last().getAttribute("data-test-id"), "rich-editor-overflow");
    for (const name of ["Heading", "Task list", "Table", "Add/Edit Links", "Add an Image or File"]) {
      assert.ok(await toolbar.getByRole("button", { name, exact: true }).isVisible());
    }

    await more.click();
    const popup = page.getByRole("dialog");
    for (const name of ["Code Block", "Highlight", "Insert diagram", "Divider", "Markdown shortcuts"]) {
      assert.ok(await popup.getByRole("button", { name, exact: true }).isVisible(), name);
    }
    await popup.getByRole("button", { name: "Quote" }).click();
    await editor.locator("blockquote").filter({ hasText: "Selected paragraph" }).waitFor();
  });

  test("shows comment composer tooltips outside its clipped border", async () => {
    await openStory("components-commentsection--empty", 1280);
    await page.locator('[data-test-id="add-comment"]').click();
    const composer = page.locator('[data-test-id="new-comment-form"]');
    const code = composer.getByRole("button", { name: "Code Block" });
    await code.hover();
    const tooltip = visibleTooltip("Code Block");
    await tooltip.waitFor({ state: "visible", timeout: 3000 });
    assert.equal(await tooltip.evaluate((element) => element.closest('[data-test-id="new-comment-form"]')), null);
  });

  test("continues typing in a new paragraph after uploading an image with the paperclip", async () => {
    await openEditorStory("components-richeditor--default", 1280);
    const editor = page.locator('[contenteditable="true"]');
    await editor.click();

    const [fileChooser] = await Promise.all([
      page.waitForEvent("filechooser"),
      page.getByRole("button", { name: "Add an Image or File" }).click(),
    ]);
    await fileChooser.setFiles({
      name: "diagram.png",
      mimeType: "image/png",
      buffer: Buffer.from(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jS0cAAAAASUVORK5CYII=",
        "base64",
      ),
    });

    await editor.and(page.locator(":focus")).waitFor({ timeout: 3000 });
    await page.keyboard.type("After the image");
    const paragraphs = editor.locator(":scope > p");
    assert.equal(await paragraphs.count(), 2);
    assert.equal(await paragraphs.first().getByRole("img", { name: "diagram.png" }).count(), 1);
    assert.equal(await paragraphs.last().textContent(), "After the image");
  });

  test("continues after all selected files and preserves text after the insertion point", async () => {
    await openEditorStory("components-richeditor--default", 1280);
    const editor = page.locator('[contenteditable="true"]');
    await editor.click();
    await page.keyboard.type("Beforeafter");
    for (let i = 0; i < "after".length; i++) await page.keyboard.press("ArrowLeft");

    const [fileChooser] = await Promise.all([
      page.waitForEvent("filechooser"),
      page.getByRole("button", { name: "Add an Image or File" }).click(),
    ]);
    await fileChooser.setFiles(
      ["first.txt", "second.txt"].map((name) => ({ name, mimeType: "text/plain", buffer: Buffer.from(name) })),
    );

    await editor.and(page.locator(":focus")).waitFor({ timeout: 3000 });
    await page.keyboard.type("Typed ");
    const paragraphs = editor.locator(":scope > p");
    assert.equal(await paragraphs.count(), 2);
    assert.match((await paragraphs.first().textContent()) ?? "", /^Before.*first\.txt.*second\.txt/);
    assert.equal(await paragraphs.last().textContent(), "Typed after");
  });

  test.each([
    ["374px check-in", "pages-projectcheckinformpage--first-check-in", 374],
    ["constrained compact editor", "components-richeditor--compact-headings", 1280],
  ])("keeps all primary controls and overflow actions usable in the %s", async (_name, story, width) => {
    await openEditorStory(story, width);
    const toolbar = page.locator('[data-test-id="rich-editor-toolbar"]');
    const primary = page.locator('[data-test-id="rich-editor-primary-controls"]');
    const overflow = page.locator('[data-test-id="rich-editor-overflow"]');
    const editor = page.locator('[contenteditable="true"]');

    if (width === 1280) {
      // Constrain the existing compact story while keeping the desktop breakpoint.
      await toolbar.locator("..").evaluate((element) => (element.style.width = "280px"));
    }
    await toolbar.scrollIntoViewIfNeeded();
    assert.equal(await primary.locator("button").count(), 4, "Keeps basic formatting and attachment upload visible");
    assert.equal(
      await primary.evaluate((element) => element.scrollWidth <= element.clientWidth),
      true,
      "Primary controls must have no horizontal scroll range",
    );
    await assertToolbarFits(toolbar, editor);
    const primaryBounds = await primary.boundingBox();
    assert.ok(primaryBounds);
    await assertControlsFit(primary.locator("button"), primaryBounds);
    assert.equal(await controlRowCount(toolbar.locator("button")), 1, "Toolbar stays on one row");

    await editor.fill("Mobile check-in");
    await editor.press("ControlOrMeta+a");
    await toolbar.locator('[data-test-id="toolbar-button-bold"]').click();
    assert.equal(await editor.locator("strong").textContent(), "Mobile check-in");

    await overflow.click();
    const popup = page.getByRole("dialog");
    await popup.waitFor();
    assert.equal(await popup.locator("button").count(), 16, "All overflow actions and Markdown help remain available");
    assert.equal(await popup.getByRole("button", { name: "Insert diagram", exact: true }).count(), 1);
    const popupBounds = await popup.boundingBox();
    assert.ok(popupBounds);
    await assertControlsFit(popup.locator("button"), popupBounds);
    await popup.getByRole("button", { name: "Heading 2", exact: true }).click();
    await editor.locator("h2").filter({ hasText: "Mobile check-in" }).waitFor();
    await editor.click();
    await editor.press("ControlOrMeta+a");
    await popup.waitFor({ state: "hidden", timeout: 3000 });
    await overflow.click();
    await popup.locator('[data-test-id="toolbar-button-highlight"]').click();
    await page.locator('[data-test-id="textYellow"]').click();
    await editor.locator('mark[data-highlight="textYellow"]').filter({ hasText: "Mobile check-in" }).waitFor();
    await editor.click();
    await popup.waitFor({ state: "hidden", timeout: 3000 });
    await overflow.click();
    await popup.locator('[data-test-id="toolbar-button-task-list"]').click();
    await editor.locator('[data-type="taskList"]').waitFor();
  });

  test("keeps the desktop controls on one row with formatting and table insertion available", async () => {
    await openEditorStory("pages-projectcheckinformpage--first-check-in", 1280);
    const toolbar = page.locator('[data-test-id="rich-editor-toolbar"]');
    const editor = page.locator('[contenteditable="true"]');
    assert.equal(await toolbar.getByRole("button", { name: "Heading", exact: true }).count(), 1);
    await toolbar.scrollIntoViewIfNeeded();
    await assertToolbarFits(toolbar, editor);
    assert.equal(await controlRowCount(toolbar.locator("button")), 1);
    await editor.fill("Desktop check-in");
    await editor.press("ControlOrMeta+a");
    await toolbar.locator('[data-test-id="toolbar-button-bold"]').click();
    assert.equal(await editor.locator("strong").textContent(), "Desktop check-in");
    await toolbar.locator('[data-test-id="toolbar-button-table"]').click();
    await editor.locator("table").waitFor();
  });

  test("keeps formatting controls visible when the editor container narrows", async () => {
    await openEditorStory("components-richeditor--default", 1280);
    const toolbar = page.locator('[data-test-id="rich-editor-toolbar"]');
    const container = toolbar.locator("..");
    const editor = page.locator('[contenteditable="true"]');
    const heading = toolbar.getByRole("button", { name: "Heading", exact: true });

    await container.evaluate((element) => (element.style.width = "566px"));
    await assertToolbarFits(toolbar, editor);
    assert.equal(await controlRowCount(toolbar.locator("button")), 1);
    assert.equal(await heading.count(), 1);
    assert.equal(await toolbar.locator('[data-test-id="toolbar-button-table"]').count(), 1);

    await editor.fill("Narrow editor draft");
    const more = toolbar.getByRole("button", { name: "More formatting options" });
    await more.click();
    await page.getByRole("dialog").getByRole("button", { name: "Divider" }).waitFor();
    await container.evaluate((element) => (element.style.width = "800px"));
    for (const name of ["Insert diagram", "Divider", "Markdown shortcuts"]) {
      await toolbar.getByRole("button", { name, exact: true }).waitFor();
    }
    assert.equal(await more.count(), 0);
    assert.equal(await page.getByRole("dialog").count(), 0);
    await assertToolbarFits(toolbar, editor);
    assert.equal(await editor.textContent(), "Narrow editor draft");

    // Embedded editors can scale the entire toolbar while keeping its layout width.
    await container.evaluate((element) => {
      element.style.transform = "scale(0.6)";
      element.style.width = "600px";
    });
    await more.waitFor({ timeout: 3000 });
    await assertToolbarFits(toolbar, editor);
    await editor.press("ControlOrMeta+a");
    await heading.click();
    await page.getByRole("menuitem", { name: "Heading 2" }).click();
    await editor.locator("h2").filter({ hasText: "Narrow editor draft" }).waitFor();
  });

  test.each([
    [768, 1024],
    [900, 1200],
    [1373, 1053],
  ])("keeps task notes within the slide-in sidebar at %s × %s", async (width, height) => {
    await openStory("pages-taskpage--template-task", width, height);
    const slideIn = page.locator('[data-test-id="task-slide-in"]');
    await slideIn.locator('[data-test-id="task-notes-empty"]').getByRole("button").click();
    const toolbar = slideIn.locator('[data-test-id="rich-editor-toolbar"]');
    const editor = slideIn.locator('[contenteditable="true"]');
    await assertToolbarFits(toolbar, editor);
    assert.equal(await controlRowCount(toolbar.locator("button")), 1);
    assert.equal(await toolbar.locator('[data-test-id="toolbar-button-table"]').count(), 1);

    const toolbarBounds = await toolbar.boundingBox();
    const sidebarBounds = await slideIn.locator('[data-test-id="task-sidebar"]').boundingBox();
    assert.ok(toolbarBounds && sidebarBounds);
    assert.ok(toolbarBounds.x + toolbarBounds.width <= sidebarBounds.x, "Notes must not overlap sidebar controls");
    await editor.fill("Task notes draft");
    assert.equal(await editor.textContent(), "Task notes draft");
  });
});

async function openStory(story: string, width: number, height = 900) {
  await page.setViewportSize({ width, height });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", story);
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
}

async function openEditorStory(story: string, width: number) {
  await openStory(story, width);
  await page.locator('[contenteditable="true"]').waitFor();
}

async function assertToolbarFits(toolbar: Locator, editor: Locator) {
  const bounds = await toolbar.boundingBox();
  const container = await toolbar.locator("..").boundingBox();
  const body = await editor.boundingBox();
  assert.ok(bounds && container && body);
  assert.ok(bounds.x >= container.x && bounds.x + bounds.width <= container.x + container.width);
  assert.ok(bounds.y + bounds.height <= body.y, "Toolbar must not overlap the editor body");
  await assertControlsFit(toolbar.locator("button"), bounds);
}

async function controlRowCount(controls: Locator) {
  return controls.evaluateAll(
    (buttons) =>
      new Set(
        buttons.map((button) => {
          const bounds = button.getBoundingClientRect();
          return Math.round(bounds.top + bounds.height / 2);
        }),
      ).size,
  );
}

async function assertControlsFit(
  controls: Locator,
  container: { x: number; y: number; width: number; height: number },
) {
  const rectangles = await controls.evaluateAll((buttons) =>
    buttons.map((button) => {
      const { x, y, width, height } = button.getBoundingClientRect();
      return { x, y, width, height };
    }),
  );
  for (const [index, bounds] of rectangles.entries()) {
    assert.ok(bounds.width > 0 && bounds.height > 0, `Control ${index} is visible`);
    assert.ok(bounds.x >= container.x && bounds.x + bounds.width <= container.x + container.width + 1);
    assert.ok(bounds.y >= container.y && bounds.y + bounds.height <= container.y + container.height + 1);
    assert.ok(bounds.x >= 0 && bounds.x + bounds.width <= (page.viewportSize()?.width ?? 0));
    for (const other of rectangles.slice(index + 1)) {
      const overlapWidth = Math.min(bounds.x + bounds.width, other.x + other.width) - Math.max(bounds.x, other.x);
      const overlapHeight = Math.min(bounds.y + bounds.height, other.y + other.height) - Math.max(bounds.y, other.y);
      assert.ok(overlapWidth <= 0 || overlapHeight <= 0, "Controls must not overlap");
    }
  }
}

function visibleTooltip(name: string) {
  return page.locator('[data-radix-popper-content-wrapper] [data-state$="-open"]').filter({ hasText: name });
}
