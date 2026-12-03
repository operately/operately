import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

test("row background presses during month navigation do not crash or block date and task clicks", async () => {
  await page.clock.install({ time: new Date("2026-12-03T12:00:00Z") });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--content-calendar");
  url.searchParams.set("viewMode", "story");
  const errors: string[] = [];
  const recordError = (error: Error) => errors.push(error.message);
  page.on("pageerror", recordError);
  try {
    await page.goto(url.href);
    await page.locator('[data-test-id="task-calendar"]').waitFor();
    await page.getByRole("button", { name: "Previous", exact: true }).click();
    await page.locator('[aria-label="Week 52"]').waitFor({ state: "detached" });
    const pressed = await page.evaluate(
      () =>
        new Promise<boolean>((resolve) => {
          const observer = new MutationObserver(() => {
            const row = document.querySelector('[aria-label="Week 52"]');
            const rowgroup = row?.parentElement;
            if (!row || !rowgroup) return;
            observer.disconnect();
            clearTimeout(timeout);
            const rect = row.getBoundingClientRect();
            for (const background of [row, rowgroup]) {
              background.dispatchEvent(
                new MouseEvent("mousedown", { bubbles: true, clientX: rect.x + 20, clientY: rect.y + 20 }),
              );
            }
            resolve(true);
          });
          const timeout = setTimeout(() => {
            observer.disconnect();
            resolve(false);
          }, 1000);
          observer.observe(document.body, { childList: true, subtree: true });
          document.querySelector<HTMLButtonElement>('[aria-label="Next"]')?.click();
        }),
    );
    assert.equal(pressed, true);
    assert.deepEqual(errors, []);
    await page.locator('[role="cell"][data-date="2026-12-22"] .calendar-date').click();
    const form = page.locator('[data-test-id="add-task-form"]');
    await form.waitFor();
    assert.match(await form.locator('[data-test-id="task-due-date"]').innerText(), /Dec 22/);
    await page.keyboard.press("Escape");
    await form.waitFor({ state: "hidden" });
    await page.locator('[data-test-id="calendar-task-editorial-0"]').click();
    await page.locator('[data-test-id="task-slide-in"]').waitFor();
    assert.deepEqual(errors, []);
  } finally {
    page.off("pageerror", recordError);
  }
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

test("scheduled and undated tasks can move to another calendar date", async () => {
  await page.clock.install({ time: new Date("2026-12-03T12:00:00Z") });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--content-calendar");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  const scheduled = page.locator('[data-test-id="calendar-task-editorial-0"]');
  const destination = page.locator('[role="cell"][data-date="2026-12-03"]');
  await scheduled.dragTo(destination);
  await destination.locator('[data-test-id="calendar-task-editorial-0"]').waitFor();

  await page.locator('[data-test-id="calendar-undated-toggle"]').click();
  const undated = page.locator('[data-undated-task="editorial-9"]');
  const trayDestination = page.locator('[role="cell"][data-date="2026-12-05"]');
  await undated.dragTo(trayDestination);
  await trayDestination.locator('[data-test-id="calendar-task-editorial-9"]').waitFor();
});

test("read-only calendar dates do not open creation or allow rescheduling", async () => {
  await page.clock.install({ time: new Date("2026-12-03T12:00:00Z") });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-spacekanbanpage--read-only-calendar");
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  const originalDate = page.locator('[role="cell"][data-date="2026-12-02"]');
  const scheduled = originalDate.locator('[data-test-id="calendar-task-editorial-0"]');
  await scheduled.waitFor();
  await page.locator('[role="cell"][data-date="2026-12-03"] .calendar-date').click();
  assert.equal(await page.locator('[data-test-id="add-task-form"]').count(), 0);
  await scheduled.dragTo(page.locator('[role="cell"][data-date="2026-12-03"]'));
  await scheduled.waitFor();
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
