import type { KpisListCompanyKpisInput } from "@/api";

export const PAGE_SIZE = 50;

export function readIndexParams(params: URLSearchParams) {
  const query = params.get("q") ?? "";
  const space = params.get("space") ?? "";
  const goal = params.get("goal") ?? "";
  const requestedPage = Number(params.get("page"));
  const page =
    Number.isSafeInteger(requestedPage * PAGE_SIZE) && Number.isInteger(requestedPage) && requestedPage > 0
      ? requestedPage
      : 1;
  const input: KpisListCompanyKpisInput = { limit: PAGE_SIZE, offset: (page - 1) * PAGE_SIZE };

  if (query.trim()) input.query = query.trim();
  if (space) input.spaceId = space;
  if (goal === "with" || goal === "without") input.hasActiveGoals = goal === "with";
  else if (goal) input.activeGoalId = goal;

  return { query, space, goal, page, input };
}
