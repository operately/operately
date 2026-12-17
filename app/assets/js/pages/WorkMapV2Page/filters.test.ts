import { builtInWorkMapView, type WorkMapViewState } from "turboui";
import { clearViewParams, readView, writeView } from "./viewParams";
import { readFilters } from "./filters";

it.each([
  ["all", [], ["active"]],
  ["goals", ["goal"], ["active"]],
  ["projects", ["project"], ["active"]],
  ["paused", [], ["paused"]],
  ["completed", [], ["closed"]],
])("opens existing %s links with equivalent filters", (tab, workTypes, lifecycle) => {
  const search = new URLSearchParams("tab=" + tab + "&view=timeline");
  expect(readFilters(search)).toEqual({ workTypes, lifecycle });
});

it("distinguishes combined lifecycle filters from an explicitly cleared lifecycle", () => {
  expect(readFilters(new URLSearchParams("lifecycle=paused&lifecycle=closed")).lifecycle).toEqual(["paused", "closed"]);
  expect(readFilters(new URLSearchParams("lifecycle=all")).lifecycle).toEqual([]);
});

it("round-trips personal adjustments and restores the shared default without removing unrelated URL parameters", () => {
  const defaults = { ...builtInWorkMapView(true), view: "timeline" as const };
  const personal: WorkMapViewState = {
    ...defaults,
    view: "table",
    sort: "due_date",
    reverseSort: true,
    columns: ["name", "reviewer", "due_date", "last_check_in_date"],
    timelineScale: "weeks",
    filters: [],
    showKpis: false,
  };
  const params = writeView(new URLSearchParams("source=home&tab=paused"), personal, defaults);
  const reloaded = new URLSearchParams(params.toString());
  expect(readView(reloaded, defaults, readFilters(reloaded))).toEqual(personal);
  expect(builtInWorkMapView(false).columns).not.toContain("last_check_in_date");
  expect(defaults.columns).not.toContain("last_check_in_date");
  const reset = clearViewParams(params);
  expect(reset.toString()).toEqual("source=home");
  expect(readView(reset, defaults, readFilters(reset))).toEqual(defaults);
});

it("uses the shared reverse sort only for its configured column unless the URL overrides it", () => {
  const defaults: WorkMapViewState = { ...builtInWorkMapView(false), sort: "name", reverseSort: true };
  const legacy = { workTypes: [], lifecycle: [] };
  expect(readView(new URLSearchParams("view=timeline"), defaults, legacy).reverseSort).toBe(true);
  expect(readView(new URLSearchParams("sort=progress"), defaults, legacy).reverseSort).toBe(false);

  const forward = { ...defaults, reverseSort: false };
  const params = writeView(new URLSearchParams(), forward, defaults);
  expect(readView(params, defaults, legacy)).toEqual(forward);
});
