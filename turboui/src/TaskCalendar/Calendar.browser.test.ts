import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

async function openCalendarStory(storyId: string, width: number, height = 900) {
  await page.setViewportSize({ width, height });
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", storyId);
  url.searchParams.set("viewMode", "story");
  await page.goto(url.href);
  await page.locator('[data-test-id="task-calendar"]').waitFor();
}

async function setClockToFirstSunday() {
  const firstSunday = new Date();
  firstSunday.setDate(1);
  firstSunday.setDate(1 + ((7 - firstSunday.getDay()) % 7));
  firstSunday.setHours(12, 0, 0, 0);
  await page.clock.setFixedTime(firstSunday);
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

test("phone month and week show every date and task without horizontal scrolling", async () => {
  await page.clock.setFixedTime(new Date(2026, 11, 4, 12));
  await openCalendarStory("pages-projectpage--calendar-view", 375);
  await page.locator('[data-test-id="calendar-undated-toggle"]').click();
  const panel = page.locator('[data-test-id="calendar-undated-panel"]');
  const agenda = page.locator('[data-test-id="calendar-agenda"]');
  const days = agenda.locator('[data-test-id="calendar-agenda-day"]');
  const toolbar = page.locator('[data-test-id="calendar-toolbar"]');

  async function assertPhoneFits() {
    const geometry = await page.evaluate(() => {
      const selectors = [
        '[data-test-id="calendar-toolbar"]',
        '[data-test-id="calendar-agenda"]',
        '[data-test-id="calendar-undated-panel"]',
      ];
      return selectors.map((selector) => {
        const element = document.querySelector<HTMLElement>(selector);
        if (!element) throw new Error(`Missing ${selector}`);
        const rect = element.getBoundingClientRect();
        return {
          left: rect.left,
          right: rect.right,
          scrollWidth: element.scrollWidth,
          clientWidth: element.clientWidth,
        };
      });
    });
    for (const element of geometry) {
      assert.ok(element.left >= -1 && element.right <= 376, "calendar content fits the phone");
      assert.ok(element.scrollWidth <= element.clientWidth + 1, "calendar content has no horizontal scroll");
    }
    assert.ok(await toolbar.locator("h2").isVisible());
  }

  await agenda.waitFor();
  assert.equal(await days.count(), 31);
  assert.equal(await days.first().getAttribute("data-date"), "2026-12-01");
  assert.equal(await days.last().getAttribute("data-date"), "2026-12-31");
  assert.equal(
    await agenda.locator('[data-date="2026-12-04"] [data-test-id^="calendar-task-mobile-calendar-"]').count(),
    3,
  );
  assert.equal(
    await agenda
      .locator('[data-date="2026-12-04"] [data-test-id^="calendar-task-mobile-calendar-"]')
      .evaluateAll((cards) => cards.map((card) => card.getAttribute("data-test-id")).join(",")),
    "calendar-task-mobile-calendar-0,calendar-task-mobile-calendar-1,calendar-task-mobile-calendar-2",
  );
  await agenda.locator('[data-test-id="calendar-task-mobile-calendar-3"]').scrollIntoViewIfNeeded();
  await assertPhoneFits();

  await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: "Week" }).click();
  assert.equal(await days.count(), 7);
  assert.equal(await days.first().getAttribute("data-date"), "2026-11-30");
  assert.equal(await days.last().getAttribute("data-date"), "2026-12-06");
  await assertPhoneFits();
  await toolbar.getByRole("button", { name: "Next", exact: true }).click();
  assert.equal(await days.first().getAttribute("data-date"), "2026-12-07");
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.locator('[data-test-id="calendar-grid-viewport"] [data-date="2026-12-07"]').first().waitFor();
  await page.setViewportSize({ width: 375, height: 900 });
  assert.equal(await days.first().getAttribute("data-date"), "2026-12-07");
  await toolbar.getByRole("button", { name: "Previous", exact: true }).click();
  assert.equal(await days.first().getAttribute("data-date"), "2026-11-30");
  await toolbar.getByRole("button", { name: "Today", exact: true }).click();
  assert.equal(await days.first().getAttribute("data-date"), "2026-11-30");
  await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: "Month" }).click();
  await toolbar.getByRole("button", { name: "Next", exact: true }).click();
  assert.equal(await days.first().getAttribute("data-date"), "2027-01-01");
  await toolbar.getByRole("button", { name: "Previous", exact: true }).click();
  assert.equal(await days.first().getAttribute("data-date"), "2026-12-01");
  await agenda.locator('[data-date="2026-12-02"] button').first().click();
  const form = page.locator('[data-test-id="add-task-form"]');
  await form.waitFor();
  assert.match(await form.locator('[data-test-id="task-due-date"]').innerText(), /Dec 2/);
  await page.keyboard.press("Escape");
  await form.waitFor({ state: "hidden" });
  await agenda.locator('[data-test-id="calendar-task-mobile-calendar-3"]').click();
  const slideIn = page.locator('[data-test-id="task-slide-in"]');
  await slideIn.waitFor();
  await slideIn.locator('[data-test-id="slide-in-close-button"]').click();
  await slideIn.waitFor({ state: "hidden" });
  await panel.locator("[data-undated-task] button").first().click();
  await slideIn.waitFor();
  assert.ok(await panel.isVisible());
});

test("phone space calendar shares the agenda and keeps read-only dates noninteractive", async () => {
  await page.clock.setFixedTime(new Date(2026, 11, 4, 12));
  await openCalendarStory("pages-spacekanbanpage--content-calendar", 375);
  const agenda = page.locator('[data-test-id="calendar-agenda"]');
  assert.equal(await agenda.locator('[data-test-id="calendar-agenda-day"]').count(), 31);
  assert.ok(await agenda.locator('[data-test-id="calendar-task-editorial-0"]').isVisible());
  assert.ok(await agenda.evaluate((element) => element.scrollWidth <= element.clientWidth + 1));

  await openCalendarStory("pages-spacekanbanpage--read-only-calendar", 375);
  const emptyDay = page.locator('[data-test-id="calendar-agenda-day"][data-date="2026-12-03"]');
  assert.equal(await emptyDay.locator("button").count(), 0);
  assert.equal(await page.getByRole("button", { name: "Add task" }).count(), 0);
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

test("presses during month navigation do not crash or block date and task clicks", async () => {
  await page.clock.setFixedTime(new Date(2026, 11, 3, 12));
  const errors: string[] = [];
  const recordError = (error: Error) => errors.push(error.message);
  page.on("pageerror", recordError);
  try {
    await openCalendarStory("pages-spacekanbanpage--content-calendar", 1280, 1000);
    await page.getByRole("button", { name: "Previous", exact: true }).click();
    await page.locator('[aria-label="Week 52"]').waitFor({ state: "detached" });
    const hitDate = await page.evaluate(
      () =>
        new Promise<string | null>((resolve) => {
          const observer = new MutationObserver(() => {
            const row = document.querySelector('[aria-label="Week 52"]');
            const rowgroup = row?.parentElement;
            if (!row || !rowgroup) return;
            observer.disconnect();
            clearTimeout(timeout);
            const rect = row.getBoundingClientRect();
            const clientX = rect.x + 20;
            const clientY = rect.y + 20;
            const target = document.elementFromPoint(clientX, clientY);
            for (const element of [target, row, rowgroup]) {
              element?.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, clientX, clientY }));
              element?.dispatchEvent(new MouseEvent("mouseup", { bubbles: true, clientX, clientY }));
            }
            resolve(target?.closest('[role="cell"]')?.getAttribute("data-date") ?? null);
          });
          const timeout = setTimeout(() => {
            observer.disconnect();
            resolve(null);
          }, 1000);
          observer.observe(document.body, { childList: true, subtree: true });
          document.querySelector<HTMLButtonElement>('[aria-label="Next"]')?.click();
        }),
    );
    assert.equal(hitDate, "2026-12-21");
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

test("a scheduled task can move to another calendar date", async () => {
  await page.clock.setFixedTime(new Date(2026, 11, 3, 12));
  await openCalendarStory("pages-spacekanbanpage--content-calendar", 1280);
  const scheduled = page.locator('[data-test-id="calendar-task-editorial-0"]');
  const destination = page.locator('[role="cell"][data-date="2026-12-03"]');
  await scheduled.dragTo(destination);
  await destination.locator('[data-test-id="calendar-task-editorial-0"]').waitFor();
});

test("read-only calendar dates do not open creation or allow rescheduling", async () => {
  await page.clock.setFixedTime(new Date(2026, 11, 3, 12));
  await openCalendarStory("pages-spacekanbanpage--read-only-calendar", 1280);
  const originalDate = page.locator('[role="cell"][data-date="2026-12-02"]');
  const scheduled = originalDate.locator('[data-test-id="calendar-task-editorial-0"]');
  await scheduled.waitFor();
  await page.locator('[role="cell"][data-date="2026-12-03"] .calendar-date').click();
  assert.equal(await page.locator('[data-test-id="add-task-form"]').count(), 0);
  await scheduled.dragTo(page.locator('[role="cell"][data-date="2026-12-03"]'));
  await scheduled.waitFor();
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

test("the project calendar overflow stays opaque and inside the viewport", async () => {
  const initialViewport = page.viewportSize();
  const url = new URL("iframe.html", process.env.TARGET_URL);
  url.searchParams.set("id", "pages-projectpage--crowded-calendar-view");
  url.searchParams.set("viewMode", "story");
  try {
    await page.goto(url.href);

    const more = page.locator('[data-test-id="task-calendar"] .calendar-more');
    await more.click();
    const dialog = page.locator('body > [role="dialog"][data-date]');
    await dialog.waitFor();
    assert.equal(await dialog.getByRole("list").getByRole("listitem").count(), 12);

    async function assertReadablePopover() {
      const result = await dialog.evaluate((element) => {
        const surface = document.createElement("div");
        surface.style.backgroundColor = "var(--color-surface-base)";
        document.body.append(surface);
        const expectedBackground = getComputedStyle(surface).backgroundColor;
        surface.remove();

        const bounds = element.getBoundingClientRect();
        const title = document.getElementById(element.getAttribute("aria-labelledby") ?? "");
        const titleBounds = title?.getBoundingClientRect();
        const topElement = titleBounds
          ? document.elementFromPoint(
              titleBounds.left + titleBounds.width / 2,
              titleBounds.top + titleBounds.height / 2,
            )
          : null;
        return {
          background: getComputedStyle(element).backgroundColor,
          expectedBackground,
          left: bounds.left,
          right: bounds.right,
          bottom: bounds.bottom,
          width: window.innerWidth,
          height: window.innerHeight,
          titleAboveGrid: Boolean(topElement && element.contains(topElement)),
        };
      });
      assert.equal(result.background, result.expectedBackground);
      assert.ok(result.left >= 8, `popover starts at ${result.left}px`);
      assert.ok(result.right <= result.width - 8, `popover ends at ${result.right}px`);
      assert.ok(result.bottom <= result.height - 8, `popover ends at ${result.bottom}px vertically`);
      assert.equal(result.titleAboveGrid, true);
    }

    await assertReadablePopover();
    await page.evaluate(() => {
      document.body.classList.replace("light", "dark");
      document.documentElement.classList.replace("light", "dark");
    });
    await assertReadablePopover();

    await page.keyboard.press("Escape");
    await dialog.waitFor({ state: "detached" });
    await page.setViewportSize({ width: 768, height: 540 });
    await more.scrollIntoViewIfNeeded();
    await more.click();
    await dialog.waitFor();
    await assertReadablePopover();
    const list = dialog.locator('[role="list"]');
    const listSizes = await list.evaluate((element) => ({
      clientHeight: element.clientHeight,
      scrollHeight: element.scrollHeight,
    }));
    assert.ok(listSizes.scrollHeight > listSizes.clientHeight, "the task list scrolls inside the popover");
    await more.evaluate((element) => {
      const scroller = element.closest(".overflow-auto");
      if (scroller) scroller.scrollLeft -= 40;
    });
    await assertReadablePopover();
    await page.setViewportSize({ width: 800, height: 540 });
    await assertReadablePopover();
    await dialog.locator("button").first().click();
    await dialog.waitFor({ state: "detached" });
  } finally {
    if (initialViewport) await page.setViewportSize(initialViewport);
  }
}, 45000);

test("unfinished tasks lead the month slots, overflow, week, and phone agenda", async () => {
  await setClockToFirstSunday();
  await openCalendarStory("pages-projectpage--prioritized-calendar-view", 1440);
  const calendar = page.locator('[data-test-id="task-calendar"]');
  const cell = calendar.locator('[role="cell"][data-date]').filter({ has: page.locator(".calendar-more") });
  const date = await cell.getAttribute("data-date");
  assert.ok(date);
  const taskIds = async (cards: ReturnType<typeof page.locator>) =>
    cards.evaluateAll((cards) =>
      cards.map((card) => card.getAttribute("data-test-id")?.replace("calendar-task-", "")).join(","),
    );
  const calendarCards = cell.locator('.calendar-event [data-test-id^="calendar-task-priority-"]');

  assert.equal(await taskIds(calendarCards), "priority-2,priority-3");
  const nextDay = calendar.locator('[role="cell"][data-date]').filter({
    has: page.locator('[data-test-id="calendar-task-priority-4"]'),
  });
  assert.equal(
    await taskIds(nextDay.locator('.calendar-event [data-test-id^="calendar-task-priority-"]')),
    "priority-5,priority-4",
  );
  await cell.locator(".calendar-more").click();
  const dialog = page.locator('body > [role="dialog"][data-date]');
  await dialog.waitFor();
  assert.equal(
    await taskIds(dialog.locator('[data-test-id^="calendar-task-priority-"]')),
    "priority-2,priority-3,priority-0,priority-1",
  );
  assert.equal(
    await dialog.locator('[data-test-id="calendar-task-priority-2"]').getAttribute("data-task-status"),
    null,
  );
  assert.equal(
    await dialog.locator('[data-test-id="calendar-task-priority-0"]').getAttribute("data-task-status"),
    "custom_closed",
  );
  await dialog.locator('[data-test-id="calendar-task-priority-0"]').click();
  await page.locator('[data-test-id="task-slide-in"]').waitFor();
  await page.locator('[data-test-id="slide-in-close-button"]').click();

  await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: "Week" }).click();
  assert.equal(
    await taskIds(
      calendar.locator(`[role="cell"][data-date="${date}"] .calendar-event [data-test-id^="calendar-task-priority-"]`),
    ),
    "priority-2,priority-3,priority-0,priority-1",
  );

  await page.setViewportSize({ width: 375, height: 900 });
  assert.equal(
    await taskIds(
      page.locator(
        `[data-test-id="calendar-agenda-day"][data-date="${date}"] [data-test-id^="calendar-task-priority-"]`,
      ),
    ),
    "priority-2,priority-3,priority-0,priority-1",
  );
  await page.getByRole("group", { name: "Calendar" }).getByRole("button", { name: "Month" }).click();
  assert.equal(
    await taskIds(
      page
        .locator('[data-test-id="calendar-agenda-day"]')
        .filter({ has: page.locator('[data-test-id="calendar-task-priority-6"]') })
        .locator('[data-test-id^="calendar-task-priority-"]'),
    ),
    "priority-6,priority-7",
  );
  assert.equal(
    await taskIds(
      page
        .locator('[data-test-id="calendar-agenda-day"]')
        .filter({ has: page.locator('[data-test-id="calendar-task-priority-8"]') })
        .locator('[data-test-id^="calendar-task-priority-"]'),
    ),
    "priority-8,priority-9",
  );
});

test("completing and reopening a task updates its visible calendar priority", async () => {
  await setClockToFirstSunday();
  await openCalendarStory("pages-projectpage--prioritized-calendar-view", 1440);
  const calendar = page.locator('[data-test-id="task-calendar"]');
  const cell = calendar.locator('[role="cell"][data-date]').filter({ has: page.locator(".calendar-more") });
  const visibleIds = () =>
    cell
      .locator('.calendar-event [data-test-id^="calendar-task-priority-"]')
      .evaluateAll((cards) =>
        cards.map((card) => card.getAttribute("data-test-id")?.replace("calendar-task-", "")).join(","),
      );
  const panel = page.locator('[data-test-id="task-slide-in"]');

  await cell.locator('[data-test-id="calendar-task-priority-3"]').click();
  await panel.waitFor();
  await panel.locator('[data-test-id="task-status"]').click();
  await page.locator('[data-test-id="status-option-done"]').click();
  assert.equal(await visibleIds(), "priority-2,priority-0");
  await panel.locator('[data-test-id="slide-in-close-button"]').click();

  await cell.locator(".calendar-more").click();
  const dialog = page.locator('body > [role="dialog"][data-date]');
  await dialog.locator('[data-test-id="calendar-task-priority-3"]').click();
  await panel.waitFor();
  await panel.locator('[data-test-id="task-status"]').click();
  await page.locator('[data-test-id="status-option-pending"]').click();
  assert.equal(await visibleIds(), "priority-2,priority-3");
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
