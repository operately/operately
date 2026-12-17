import assert from "node:assert/strict";
import type { Page } from "playwright";

declare const page: Page;

test("the editable reviewer fits its cell alongside the default Work Map columns", async () => {
  await page.setViewportSize({ width: 1220, height: 800 });
  await page.goto(
    new URL("iframe.html?id=pages-work-map-v2--inline-editing&viewMode=story", process.env.TARGET_URL).href,
  );

  await page.getByRole("button", { name: "Display", exact: true }).click();
  await page.getByRole("menuitem", { name: /Columns/ }).press("ArrowRight");
  await page.getByRole("menuitemcheckbox", { name: "Space", exact: true }).click();
  await page.keyboard.press("Escape");
  await page.keyboard.press("Escape");

  const table = page.getByRole("table");
  await table.getByRole("columnheader").nth(7).waitFor();
  const row = table
    .getByRole("row")
    .filter({ has: page.getByRole("link", { name: "GitHub Enterprise", exact: true }) });
  await row.getByRole("button", { name: /Filip/ }).click();
  await page.getByRole("button", { name: "Remove reviewer", exact: true }).click();

  const reviewer = row.getByRole("button", { name: "Assign reviewer", exact: true });
  assert.ok(
    await reviewer.evaluate((button) => {
      const cell = button.closest("td");
      return cell && button.getBoundingClientRect().right <= cell.getBoundingClientRect().right;
    }),
  );
  await reviewer.click();
  await page.getByRole("dialog").getByRole("textbox").waitFor();
});

test("the last check-in date column is optional and displays dates in the viewer's time zone", async () => {
  await page.setViewportSize({ width: 1440, height: 800 });
  await page.goto(
    new URL("iframe.html?id=pages-work-map-v2--check-in-dates&viewMode=story", process.env.TARGET_URL).href,
  );

  const table = page.getByRole("table");
  const headers = table.getByRole("columnheader");
  const dateHeader = table.getByRole("columnheader", { name: "Last check-in date", exact: true });
  await headers.first().waitFor();
  assert.equal(await dateHeader.count(), 0);

  await page.getByRole("button", { name: "Display", exact: true }).click();
  await page.getByRole("menuitem", { name: /Columns/ }).press("ArrowRight");
  const dateChoice = page.getByRole("menuitemcheckbox", { name: "Last check-in date", exact: true });
  assert.equal(await dateChoice.getAttribute("aria-checked"), "false");
  const choices = await page.getByRole("menuitemcheckbox").allInnerTexts();
  assert.equal(choices[choices.indexOf("Status") + 1], "Last check-in date");
  await dateChoice.click();
  await dateHeader.waitFor();
  assert.equal(await dateHeader.getByRole("button").count(), 0);
  assert.equal(await headers.nth(1).innerText(), "Status");
  assert.equal(await headers.nth(2).innerText(), "Last check-in date");

  const date = table.locator('time[datetime="2026-11-10T18:00:00Z"]');
  assert.match(await date.innerText(), /Nov 11\b/);
  const withoutCheckIn = table.getByRole("row", { name: /Improve first-run onboarding/ });
  assert.equal(await withoutCheckIn.getByRole("cell").nth(1).innerText(), "—");

  await dateChoice.click();
  await dateHeader.waitFor({ state: "detached" });
});

test("table headers and the Display menu select the same Work Map sort", async () => {
  await page.setViewportSize({ width: 1440, height: 805 });
  const url = new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL);
  await page.goto(url.href);

  const table = page.getByRole("table");
  const name = table.getByRole("columnheader", { name: "Name", exact: true });
  const rowNames = () => table.getByRole("rowheader").getByRole("link").allTextContents();
  await name.getByRole("button").press("Enter");
  assert.equal(await name.getAttribute("aria-sort"), "ascending");
  const alphabetical = await rowNames();
  assert.equal(alphabetical[0], "Community office hours");

  await name.getByRole("button").click();
  assert.equal(await name.getAttribute("aria-sort"), "descending");
  assert.equal(
    await name.getByRole("button").evaluate((button) => getComputedStyle(button).textDecorationLine),
    "none",
  );
  const reverseAlphabetical = await rowNames();
  assert.equal(reverseAlphabetical[0], "Ship Nexus Dynamics v1.2");

  await page.getByRole("button", { name: "Display", exact: true }).click();
  await page.getByRole("menuitem", { name: /Sort within each goal/ }).press("ArrowRight");
  assert.equal(
    await page.getByRole("menuitemcheckbox", { name: "Name", exact: true }).getAttribute("aria-checked"),
    "true",
  );
  await page.getByRole("menuitemcheckbox", { name: "Progress", exact: true }).click();
  await page.keyboard.press("Escape");
  await page.keyboard.press("Escape");

  const progress = table.getByRole("columnheader", { name: "Progress", exact: true });
  assert.equal(await progress.getAttribute("aria-sort"), "descending");
  assert.equal(await name.getAttribute("aria-sort"), null);
  await progress.getByRole("button").click();
  assert.equal(await progress.getAttribute("aria-sort"), "ascending");
  await progress.getByRole("button").click();
  assert.equal(await progress.getAttribute("aria-sort"), "descending");
});

test("Work Map status badges use a fill without an outline or shadow", async () => {
  const url = new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL);
  await page.goto(url.href);

  const badge = page.locator('[data-test-id="work-map-status"] > span').first();
  const { color, width, shadow } = await badge.evaluate((element) => {
    const style = getComputedStyle(element);
    return { color: style.backgroundColor, width: style.borderTopWidth, shadow: style.boxShadow };
  });

  assert.equal(width, "0px");
  assert.equal(shadow, "none");
  assert.notEqual(color, "rgba(0, 0, 0, 0)");
});

test("phone filters stay in one toolbar row as selections change", async () => {
  await page.setViewportSize({ width: 320, height: 800 });
  await page.goto(new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href);

  const filter = page.getByRole("button", { name: /^Filter/ });
  const actions = page.getByRole("button", { name: "Actions", exact: true });
  const reset = page.getByRole("button", { name: "Reset view", exact: true });
  await filter.click();
  for (const [field, choice] of [
    ["Work type", "Projects"],
    ["Goal status", "Check-in pending"],
    ["Project status", "On track"],
  ]) {
    await page
      .getByRole("group", { name: field, exact: true })
      .getByRole("menuitemcheckbox", { name: choice, exact: true })
      .click();
  }
  await page.keyboard.press("Escape");
  await page.getByRole("button", { name: /Filter.*4/ }).waitFor();

  for (const width of [320, 393, 428]) {
    await page.setViewportSize({ width, height: 800 });
    const [toggle, filters, more, resetBox] = await Promise.all([
      page.getByRole("button", { name: "Table", exact: true }).boundingBox(),
      filter.boundingBox(),
      actions.boundingBox(),
      reset.boundingBox(),
    ]);
    assert.ok(toggle && filters && more && resetBox);
    const center = toggle.y + toggle.height / 2;
    assert.ok([filters, more].every((box) => box.y <= center && center <= box.y + box.height));
    assert.ok(more.x + more.width <= width);
    assert.ok(resetBox.y >= more.y + more.height);
    assert.ok(Math.abs(resetBox.x + resetBox.width - (more.x + more.width)) < 1);
  }

  await reset.click();
  await page.getByRole("button", { name: /Filter.*1/ }).waitFor();
  await reset.waitFor({ state: "detached" });
  await actions.click();
  await page.getByRole("menuitemcheckbox", { name: "Show KPIs" }).waitFor();
  await page.locator('[data-test-id="work-map-organize"]').click();
  await page.locator('[data-test-id="cancel-organize"]').waitFor();
});

test("narrow screens keep room for the goal name and sticky headings", async () => {
  await page.setViewportSize({ width: 320, height: 400 });
  await page.goto(
    new URL("iframe.html?id=pages-work-map-v2--empty-kpi-strip&viewMode=story", process.env.TARGET_URL).href,
  );
  const table = page.getByRole("table");
  const goal = table.getByRole("rowheader").first().getByRole("link");
  const box = await goal.boundingBox();
  assert.ok(box && box.width > 80);
  const header = table.getByRole("columnheader").first();
  await table.getByRole("rowheader").last().scrollIntoViewIfNeeded();
  assert.ok(await header.evaluate((el) => el.getBoundingClientRect().top >= 0));
});

test("the empty KPI strip keeps its links and message on the same baseline", async () => {
  await page.setViewportSize({ width: 1552, height: 800 });
  await page.goto(
    new URL("iframe.html?id=pages-work-map-v2--empty-kpi-strip&viewMode=story", process.env.TARGET_URL).href,
  );
  const strip = page.getByRole("region", { name: "KPIs" });
  await strip.getByRole("button").waitFor();
  const [link, message, trigger] = await Promise.all([
    strip.getByRole("link").boundingBox(),
    strip.getByText("No KPIs yet.", { exact: true }).boundingBox(),
    strip.getByRole("button").boundingBox(),
  ]);
  assert.ok(link && message && trigger);
  assert.equal(link.y, message.y);
  assert.equal(link.height, message.height);
  assert.equal(trigger.y + trigger.height / 2, message.y + message.height / 2);
  assert.equal(trigger.x - message.x - message.width, 14);
  assert.equal(
    await strip.getByRole("button").evaluate((el) => getComputedStyle(el).lineHeight),
    `${message.height}px`,
  );
});

test("milestones at the start of the week stay clear of continuation arrows", async () => {
  const timeline = await page.context().newPage();
  try {
    await timeline.clock.setFixedTime(new Date("2026-11-18T12:00:00Z"));
    await timeline.goto(
      new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href,
    );
    await timeline.getByRole("button", { name: "Timeline", exact: true }).click();
    await timeline.getByRole("button", { name: "Months" }).click();
    await timeline.getByRole("menuitem", { name: "Weeks" }).click();
    const bar = timeline.locator('[aria-label^="Custom automations ·"]');
    await bar.locator('[aria-label^="Beta ·"]').waitFor();
    assert.equal(await bar.locator("svg").count(), 0);
  } finally {
    await timeline.close();
  }
});

test("quarters span New Year and keep short bars readable by keyboard", async () => {
  const timeline = await page.context().newPage();
  try {
    await timeline.setViewportSize({ width: 1440, height: 800 });
    await timeline.clock.setFixedTime(new Date("2026-12-17T12:00:00Z"));
    await timeline.goto(
      new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href,
    );
    await timeline.getByRole("button", { name: "Timeline", exact: true }).click();
    await timeline.getByRole("button", { name: "Months" }).click();
    await timeline.getByRole("menuitem", { name: "Quarters" }).click();
    const range = timeline.getByText(/Jul 2026.*Jun 2027/);
    await range.waitFor({ timeout: 5000 });
    const bar = timeline.locator('[aria-label^="GitHub Enterprise ·"]');
    assert.equal(await bar.getByText("GitHub Enterprise").isVisible(), false);
    await bar.focus();
    await timeline
      .getByRole("tooltip")
      .filter({ hasText: /GitHub Enterprise.*Nov.*Dec/ })
      .waitFor({ timeout: 4000 });
    await timeline.getByRole("button", { name: "Next", exact: true }).click();
    await range.waitFor({ state: "detached", timeout: 4000 });
    await timeline.getByRole("button", { name: "Today" }).click();
    await range.waitFor({ timeout: 4000 });
  } finally {
    await timeline.close();
  }
});

test("Work Map remembers collapsed and re-expanded goals after reload", async () => {
  await page.goto(new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href);
  const table = page.getByRole("table");
  const toggle = table.getByRole("button", { name: /Grow adoption/ });
  const child = table.getByRole("link", { name: "Design partner program" });

  await child.waitFor();
  await toggle.click();
  await page.reload();
  assert.equal(await toggle.getAttribute("aria-expanded"), "false");
  assert.equal(await child.count(), 0);

  await toggle.click();
  await page.reload();
  assert.equal(await toggle.getAttribute("aria-expanded"), "true");
  assert.ok(await child.isVisible());
});

test("Work Map child rows have a 24 px desktop indent", async () => {
  await page.setViewportSize({ width: 1280, height: 800 });
  const url = new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL);
  await page.goto(url.href);

  const names = page.getByRole("table").getByRole("rowheader");
  await names.first().getByRole("button", { expanded: true }).waitFor();
  const parent = await names.first().getByRole("link").boundingBox();
  const child = await names.nth(1).getByRole("link").boundingBox();

  assert.ok(parent && child);
  assert.equal(child.x - parent.x, 24);
});

test.each([375, 1280])("Status adapts to visible check-ins while Progress stays in place at %i px", async (width) => {
  await page.setViewportSize({ width, height: 800 });
  const url = new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL);
  await page.goto(url.href);

  const table = page.getByRole("table");
  const status = table.getByRole("columnheader", { name: "Status", exact: true });
  const progress = table.getByRole("columnheader", { name: "Progress", exact: true });
  const pendingBadge = table.getByText("Check-in pending", { exact: true });
  await pendingBadge.waitFor();
  await page.evaluate(async () => {
    await document.fonts.ready;
  });

  const badgeFitsOnOneLine = await pendingBadge.evaluate((badge) => {
    const style = getComputedStyle(badge);
    const verticalPadding = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom);
    return badge.clientHeight - verticalPadding <= parseFloat(style.lineHeight);
  });
  assert.ok(badgeFitsOnOneLine);

  const [wideStatus, initialProgress] = await Promise.all([status.boundingBox(), progress.boundingBox()]);
  assert.ok(wideStatus && initialProgress);

  await table.getByRole("button", { name: "Collapse Ship Nexus Dynamics v1.2", exact: true }).click();
  await pendingBadge.waitFor({ state: "detached" });

  const [compactStatus, compactProgress] = await Promise.all([status.boundingBox(), progress.boundingBox()]);
  assert.ok(compactStatus && compactProgress);
  assert.ok(compactStatus.width < wideStatus.width);
  assert.equal(compactProgress.x, initialProgress.x);
  assert.equal(compactProgress.width, initialProgress.width);

  await table.getByRole("button", { name: "Expand Ship Nexus Dynamics v1.2", exact: true }).click();
  await pendingBadge.waitFor();
  assert.equal((await status.boundingBox())?.width, wideStatus.width);
});

test("the Work Map table fits the viewport and keeps progress tracks aligned", async () => {
  const url = new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL);
  await page.goto(url.href);
  const table = page.getByRole("table");
  for (const [width, columns] of [
    [375, 3],
    [1050, 6],
    [1279, 7],
  ] as const) {
    await page.setViewportSize({ width, height: 800 });
    await table
      .getByRole("columnheader")
      .nth(columns - 1)
      .waitFor();
    await table.getByRole("columnheader").nth(columns).waitFor({ state: "detached" });
    assert.ok(
      await table.evaluate((el) => {
        const container = el.parentElement;
        return container && container.scrollWidth <= container.clientWidth;
      }),
    );
    const tracks = await table.locator('[role="progress-bar"]').evaluateAll((bars) =>
      bars.map((bar) => {
        const { width, height } = bar.getBoundingClientRect();
        return { width, height };
      }),
    );
    assert.ok(tracks.length > 1);
    for (const { width, height } of tracks) {
      assert.equal(width, 70);
      assert.equal(height, 6);
    }

    const percentageLabels = table.getByText(/^\d+%$/);
    const labelWidths = await percentageLabels.evaluateAll((labels) =>
      labels.map((label) => label.getBoundingClientRect().width),
    );
    assert.equal(labelWidths.length, tracks.length);
    assert.ok(labelWidths.every((width) => width <= 1));
  }
});

test("Work Map uses room freed by a column toggle as the window narrows", async () => {
  await page.setViewportSize({ width: 1016, height: 800 });
  await page.goto(new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href);

  const table = page.getByRole("table");
  const champion = table.getByRole("columnheader", { name: "Champion", exact: true });
  const name = table.getByRole("columnheader", { name: "Name", exact: true });
  const nextStep = table.getByRole("columnheader", { name: "Next step", exact: true });
  await champion.waitFor({ timeout: 4000 });
  assert.equal(await nextStep.count(), 0);

  await page.getByRole("button", { name: "Display", exact: true }).click();
  await page.getByRole("menuitem", { name: /Columns/ }).press("ArrowRight");
  const nextStepChoice = page.getByRole("menuitemcheckbox", { name: "Next step", exact: true });
  await page.getByRole("menuitemcheckbox", { name: "Space", exact: true }).press("Enter");
  await nextStep.waitFor();
  const spaceChoice = page.getByRole("menuitem", { name: "Space", exact: true });
  assert.ok(await spaceChoice.evaluate((element) => element === document.activeElement));
  assert.equal(await nextStepChoice.getAttribute("aria-checked"), "true");
  assert.ok(((await name.boundingBox())?.width ?? 0) >= 352);

  await page.keyboard.press("Escape");
  await page.keyboard.press("Escape");
  await page.setViewportSize({ width: 1280, height: 800 });
  await nextStep.waitFor();
  const space = table.getByRole("columnheader", { name: "Space", exact: true });
  assert.equal(await space.count(), 0);

  await page.getByRole("button", { name: "Display", exact: true }).click();
  await page.getByRole("menuitem", { name: /Columns/ }).press("ArrowRight");
  await page.getByRole("menuitemcheckbox", { name: "Space", exact: true }).click();
  await space.waitFor();
  await page.keyboard.press("Escape");
  await page.keyboard.press("Escape");
  await page.setViewportSize({ width: 1016, height: 800 });
  await nextStep.waitFor({ state: "detached", timeout: 4000 });
  assert.equal(await space.count(), 1);
});

test("adding a Work Map column that does not fit offers a swap before hiding anything", async () => {
  await page.setViewportSize({ width: 1100, height: 800 });
  await page.goto(new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href);

  const table = page.getByRole("table");
  const reviewer = table.getByRole("columnheader", { name: "Reviewer", exact: true });
  const nextStep = table.getByRole("columnheader", { name: "Next step", exact: true });
  await nextStep.waitFor();
  const initialHeaders = await table.getByRole("columnheader").allTextContents();
  const display = page.getByRole("button", { name: "Display", exact: true });
  await display.click();
  await page.getByRole("menuitem", { name: /Columns/ }).press("ArrowRight");
  await page.getByRole("menuitem", { name: "Reviewer", exact: true }).press("Enter", { timeout: 4000 });
  assert.deepEqual(await table.getByRole("columnheader").allTextContents(), initialHeaders);
  await page.getByRole("menuitem", { name: "Replace Next step", exact: true }).press("Enter");
  await reviewer.waitFor();
  assert.deepEqual(
    await table.getByRole("columnheader").allTextContents(),
    initialHeaders.map((name) => (name === "Next step" ? "Reviewer" : name)),
  );

  await page.setViewportSize({ width: 1016, height: 800 });
  await reviewer.waitFor({ state: "detached" });
  await page.setViewportSize({ width: 1440, height: 800 });
  await reviewer.waitFor();
  assert.equal(await nextStep.count(), 0);

  await page.getByRole("button", { name: "Display", exact: true, expanded: false }).press("Enter");
  await page.getByRole("menuitem", { name: /Columns/ }).press("ArrowRight");
  await page.getByRole("menuitemcheckbox", { name: "Next step", exact: true }).click();
  await nextStep.waitFor();
  assert.equal(await table.getByRole("columnheader").count(), 8);
});

test("the phone picker can swap in Reviewer and restore other selections on wider screens", async () => {
  await page.setViewportSize({ width: 375, height: 800 });
  await page.goto(new URL("iframe.html?id=pages-work-map-v2--active-work&viewMode=story", process.env.TARGET_URL).href);

  const table = page.getByRole("table");
  const status = table.getByRole("columnheader", { name: "Status", exact: true });
  const reviewer = table.getByRole("columnheader", { name: "Reviewer", exact: true });
  const dueDate = table.getByRole("columnheader", { name: "Due date", exact: true });
  await status.waitFor();
  assert.equal(await dueDate.count(), 0);
  await page.getByRole("button", { name: "Actions", exact: true }).click();
  const columns = page.getByRole("group", { name: "Columns", exact: true });
  await columns.getByRole("menuitem", { name: /^Next step/ }).click();
  await columns.getByText("Hide more columns to make room.", { exact: true }).waitFor();
  await columns.getByRole("menuitem", { name: "Reviewer", exact: true }).click();
  await columns.getByRole("menuitem", { name: "Replace Status", exact: true }).click({ timeout: 4000 });

  await reviewer.waitFor();
  assert.equal(await status.count(), 0);
  assert.equal(await table.getByRole("columnheader", { name: "Progress", exact: true }).count(), 1);
  assert.equal(await dueDate.count(), 0);

  await page.setViewportSize({ width: 1440, height: 800 });
  await dueDate.waitFor();
  assert.equal(await reviewer.count(), 1);
  assert.equal(await status.count(), 0);
});
