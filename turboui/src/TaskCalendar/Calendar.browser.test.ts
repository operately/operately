import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

test("overdue tasks remain marked in month, week, and the overflow list", async () => {
  await page.clock.setFixedTime(new Date(2026, 11, 15, 12));
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--content-calendar");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);

  const card = page.locator('[data-test-id="calendar-task-editorial-3"]');
  await card.waitFor();
  await card.locator('[data-test-id="calendar-task-overdue"]').waitFor();
  await card.locator('[data-test-id="calendar-task-status-label"]').waitFor();
  assert.equal(await card.getAttribute("data-task-status"), "pending");

  const cell = page.locator('[role="cell"][data-date]').filter({ has: card });
  await cell.locator(".calendar-more").click();
  const overflowCard = page.locator('[data-test-id="calendar-task-editorial-4"]').last();
  await overflowCard.locator('[data-test-id="calendar-task-overdue"]').waitFor();

  await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: "Week" }).click();
  await page.getByRole("button", { name: "Previous" }).click();
  await card.locator('[data-test-id="calendar-task-overdue"]').waitFor();
  await card.locator('[data-test-id="calendar-task-status-label"]').waitFor();
  assert.equal(await card.getAttribute("data-task-status"), "pending");
});

test("a crowded day opens its extra tasks while dragging is enabled", async () => {
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--content-calendar");
  url.searchParams.set("viewMode", "story");
  const errors: string[] = [];
  const recordError = (error: Error) => errors.push(error.message);
  page.on("pageerror", recordError);
  try {
    await page.goto(url.href);
    const card = page.locator('[data-test-id="calendar-task-editorial-3"]');
    await card.waitFor();
    const cell = page.locator('[role="cell"][data-date]').filter({ has: card });
    await cell.locator(".calendar-more").click();
    const hiddenTask = page.locator('[data-test-id="calendar-task-editorial-4"]').last();
    await hiddenTask.waitFor();
    assert.match(await hiddenTask.innerText(), /\+2/);
    await hiddenTask.click();
    await page.locator('[data-test-id="task-slide-in"]').waitFor();
    assert.deepEqual(errors, []);
  } finally {
    page.off("pageerror", recordError);
  }
});

test("C opens one calendar task form and Enter creates a task with the default status", async () => {
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--content-calendar");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  await page.locator('[data-test-id="calendar-task-editorial-0"]').waitFor();
  const form = page.locator('[data-test-id="add-task-form"]');
  await page.keyboard.press("c");
  const title = form.locator('[data-test-id="task-title-input"]');
  await title.waitFor();
  assert.equal(await title.evaluate((el) => el === document.activeElement), true);
  assert.equal(await form.locator('[data-test-id="task-create-status"]').count(), 0);
  assert.equal(await form.locator('[contenteditable="true"]').count(), 1);
  await page.keyboard.type("Check copy");
  assert.equal(await title.inputValue(), "Check copy");
  await page.keyboard.press("Enter");
  await form.waitFor({ state: "hidden" });
  await page.locator('[data-test-id="calendar-undated-toggle"]').click();
  const task = page.locator('[data-undated-task^="mock-task-"] [data-task-status]');
  await task.waitFor();
  assert.equal(await task.getAttribute("data-task-status"), "pending");

  url.searchParams.set("id", "pages-spacekanbanpage--read-only-calendar");
  await page.goto(url.href);
  await page.locator('[data-test-id="calendar-task-editorial-0"]').waitFor();
  await page.keyboard.press("c");
  assert.equal(await form.count(), 0);
});

test("archiving a completed task removes its calendar card and closes the panel", async () => {
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--content-calendar");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  const card = page.locator('[data-test-id="calendar-task-editorial-2"]');
  await card.click();
  const panel = page.locator('[data-test-id="task-slide-in"]');
  await panel.waitFor();
  const archive = panel.locator('[data-test-id="archive-task"]');
  assert.equal(await archive.count(), 1);
  await archive.click();
  await page.locator('[data-test-id="archive-task-confirmation-confirm"]').click();
  await panel.waitFor({ state: "hidden" });
  await card.waitFor({ state: "detached" });
});
