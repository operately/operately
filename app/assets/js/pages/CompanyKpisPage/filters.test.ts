import { PAGE_SIZE, readIndexParams } from "./filters";

it("applies bookmarked filters and pagination to the index query", () => {
  const params = new URLSearchParams({ q: " teams ", space: "product", goal: "grow", page: "2" });
  expect(readIndexParams(params).input).toEqual({
    query: "teams",
    spaceId: "product",
    activeGoalId: "grow",
    limit: PAGE_SIZE,
    offset: PAGE_SIZE,
  });
});

it.each([
  ["with", true],
  ["without", false],
])("filters by goal presence for %s", (goal, expected) => {
  const { input } = readIndexParams(new URLSearchParams({ goal: String(goal), page: "-1" }));
  expect(input).toEqual({ hasActiveGoals: expected, limit: PAGE_SIZE, offset: 0 });
});
