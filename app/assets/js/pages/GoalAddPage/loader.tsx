import Api, { Goal, Space } from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { assertPresent } from "@/utils/assertions";

const DISABLED_SPACE_INPUT = { id: "" };
const DISABLED_GOAL_INPUT = { id: "" };
const DISABLED_SPACES_INPUT = {};

export async function loader({ request }) {
  const searchParams = new URL(request.url).searchParams;
  const spaceId = searchParams.get("spaceId");
  const parentGoalId = searchParams.get("parentGoalId");
  const spaceInput = spaceId ? { id: spaceId } : null;
  const parentGoalInput = parentGoalId ? { id: parentGoalId } : null;
  const spacesInput = spaceInput ? null : { accessLevel: "edit_access" as const };

  await Promise.all([
    spaceInput ? Api.spaces.getQuery(spaceInput) : Promise.resolve(),
    parentGoalInput ? Api.goals.getQuery(parentGoalInput) : Promise.resolve(),
    spacesInput ? Api.spaces.listQuery(spacesInput) : Promise.resolve(),
  ]);

  return { spaceInput, parentGoalInput, spacesInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData(): { space: Space | null; parentGoal: Goal | null } {
  const { spaceInput, parentGoalInput, spacesInput } = Pages.useLoadedData<LoaderResult>();
  const { data: spaceData } = useLoadedQuery({
    ...Api.spaces.getQueryOptions(spaceInput ?? DISABLED_SPACE_INPUT),
    enabled: spaceInput != null,
  });
  const { data: parentGoalData } = useLoadedQuery({
    ...Api.goals.getQueryOptions(parentGoalInput ?? DISABLED_GOAL_INPUT),
    enabled: parentGoalInput != null,
  });
  const { data: spacesData } = useLoadedQuery({
    ...Api.spaces.listQueryOptions(spacesInput ?? DISABLED_SPACES_INPUT),
    enabled: spacesInput != null,
  });

  if (spaceInput && !spaceData?.space) {
    throw new Error(`Space data is unavailable for space "${spaceInput.id}"`);
  }
  if (parentGoalInput && !parentGoalData?.goal) {
    throw new Error(`Goal data is unavailable for goal "${parentGoalInput.id}"`);
  }
  if (spacesInput) {
    assertPresent(spacesData?.spaces, "Space list is unavailable");
  }

  const editableSpaces = spacesData?.spaces ?? [];
  const soleEditableSpace = editableSpaces.length === 1 ? (editableSpaces[0] ?? null) : null;

  return {
    space: spaceInput ? (spaceData?.space ?? null) : soleEditableSpace,
    parentGoal: parentGoalInput ? (parentGoalData?.goal ?? null) : null,
  };
}
