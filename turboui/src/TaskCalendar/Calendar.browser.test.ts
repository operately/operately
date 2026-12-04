import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

async function openCalendarStory(storyId: string, width: number) {
  await page.setViewportSize({ width, height: 900 });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", storyId);
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  await page.locator('[data-test-id="task-calendar"] [role="columnheader"]').first().waitFor();
}

async function calendarGeometry() {
  return page.evaluate(() => {
    const grid = document.querySelector<HTMLElement>('[data-test-id="calendar-grid-viewport"]');
    const panel = document.querySelector<HTMLElement>('[data-test-id="calendar-undated-panel"]');
    if (!grid) throw new Error("Calendar grid viewport is missing");
    const viewport = grid.getBoundingClientRect();
    const headers = Array.from(grid.querySelectorAll<HTMLElement>('[role="columnheader"]'));
    const cells = Array.from(grid.querySelectorAll<HTMLElement>('[role="cell"][data-date]')).slice(0, 7);
    return {
      viewport: { left: viewport.left, right: viewport.right, top: viewport.top },
      headers: headers.map((element) => {
        const rect = element.getBoundingClientRect();
        return { left: rect.left, right: rect.right };
      }),
      cells: cells.map((element) => {
        const rect = element.getBoundingClientRect();
        return { left: rect.left, right: rect.right };
      }),
      panel: panel ? { top: panel.getBoundingClientRect().top, right: panel.getBoundingClientRect().right } : null,
      scrollWidth: grid.scrollWidth,
      clientWidth: grid.clientWidth,
      pageScrollWidth: document.documentElement.scrollWidth,
      pageClientWidth: document.documentElement.clientWidth,
    };
  });
}

function assertAllDaysFit(geometry: Awaited<ReturnType<typeof calendarGeometry>>) {
  assert.equal(geometry.headers.length, 7);
  assert.equal(geometry.cells.length, 7);
  assert.ok(geometry.scrollWidth <= geometry.clientWidth + 1, "the calendar should not need horizontal scrolling");
  for (const day of [...geometry.headers, ...geometry.cells]) {
    assert.ok(day.left >= geometry.viewport.left - 1, "each day starts inside the calendar viewport");
    assert.ok(day.right <= geometry.viewport.right + 1, "each day ends inside the calendar viewport");
  }
  assert.ok(geometry.pageScrollWidth <= geometry.pageClientWidth + 1, "the calendar must not widen the page");
}

test("project calendar stacks undated tasks at 768px and restores the side panel after resizing", async () => {
  await openCalendarStory("pages-projectpage--calendar-view", 768);
  const toggle = page.locator('[data-test-id="calendar-undated-toggle"]');
  await toggle.click();
  assert.equal(await toggle.getAttribute("aria-expanded"), "true");

  for (const view of ["Month", "Week"]) {
    await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: view }).click();
    const geometry = await calendarGeometry();
    assertAllDaysFit(geometry);
    assert.ok(geometry.panel && geometry.panel.top < geometry.viewport.top, "undated tasks sit above the grid");
  }

  await toggle.click();
  assert.equal(await toggle.getAttribute("aria-expanded"), "false");
  assertAllDaysFit(await calendarGeometry());
  await toggle.click();
  await page.setViewportSize({ width: 1440, height: 900 });
  const wide = await calendarGeometry();
  assertAllDaysFit(wide);
  assert.ok(wide.panel && wide.panel.right > wide.viewport.right, "undated tasks return to the right");
  await page.setViewportSize({ width: 768, height: 900 });
  assertAllDaysFit(await calendarGeometry());
});

test("narrow project calendar scrolls locally through Sunday", async () => {
  await openCalendarStory("pages-projectpage--calendar-view", 375);
  await page.locator('[data-test-id="calendar-undated-toggle"]').click();
  const panel = page.locator('[data-test-id="calendar-undated-panel"]');
  const before = await calendarGeometry();
  assert.ok(before.panel && before.panel.top < before.viewport.top);
  assert.ok(before.scrollWidth > before.clientWidth, "the narrow calendar has a scrollable grid");
  assert.ok((before.headers[6]?.right ?? 0) > before.viewport.right, "Sunday starts outside the viewport");
  assert.ok(before.pageScrollWidth <= before.pageClientWidth + 1, "horizontal overflow stays inside the calendar");
  assert.ok(await panel.evaluate((element) => element.scrollHeight > element.clientHeight));
  await panel.evaluate((element) => {
    element.scrollTop = element.scrollHeight;
  });
  assert.ok(
    await panel
      .locator("[data-undated-task]")
      .last()
      .evaluate((task) => {
        const taskBottom = task.getBoundingClientRect().bottom;
        const panelBottom = task.closest("aside")?.getBoundingClientRect().bottom ?? 0;
        return taskBottom <= panelBottom;
      }),
    "scrolling the panel reaches its last task",
  );

  await page.locator('[data-test-id="calendar-grid-viewport"]').evaluate((grid) => {
    grid.scrollLeft = grid.scrollWidth;
  });
  const after = await calendarGeometry();
  assert.ok((after.headers[6]?.right ?? Infinity) <= after.viewport.right + 1, "scrolling reaches Sunday");
  assert.ok((after.cells[6]?.right ?? Infinity) <= after.viewport.right + 1, "Sunday cells are reachable too");
});

test("space calendar shares the stacked layout", async () => {
  await openCalendarStory("pages-spacekanbanpage--content-calendar", 768);
  await page.locator('[data-test-id="calendar-undated-toggle"]').click();
  assertAllDaysFit(await calendarGeometry());
  await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: "Week" }).click();
  assertAllDaysFit(await calendarGeometry());
});

test("stacked project calendar keeps task opening and drag-to-schedule working", async () => {
  await openCalendarStory("pages-projectpage--calendar-view", 768);
  await page.locator('[data-test-id="calendar-undated-toggle"]').click();
  const panel = page.locator('[data-test-id="calendar-undated-panel"]');
  const undatedTask = panel.locator("[data-undated-task]").first();
  const taskId = await undatedTask.getAttribute("data-undated-task");
  assert.ok(taskId);

  await undatedTask.locator("button").click();
  const slideIn = page.locator('[data-test-id="task-slide-in"]');
  await slideIn.waitFor();
  await slideIn.locator('[data-test-id="slide-in-close-button"]').click();
  await slideIn.waitFor({ state: "hidden" });

  await page.locator(".calendar-event").first().click();
  await slideIn.waitFor();
  await slideIn.locator('[data-test-id="slide-in-close-button"]').click();
  await slideIn.waitFor({ state: "hidden" });

  await undatedTask.dragTo(page.locator('[role="cell"][data-date]').first());
  await panel.locator(`[data-undated-task="${taskId}"]`).waitFor({ state: "detached" });
  await page.locator(`[data-test-id="calendar-task-${taskId}"]`).waitFor();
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
