import Api, { type WorkMapsGetSettingsInput } from "@/api";
import { queryClient } from "@/api/queryClient";

export async function loadCompanyWorkMap() {
  const workMapInput = { includeReviewer: true };
  await Api.companies.getWorkMapQuery(workMapInput);
  return { workMapInput, spaceInput: null };
}

export async function loadSpaceWorkMap(id: string) {
  const workMapInput = {
    spaceId: id,
    includeReviewer: true,
    includeCrossSpaceParents: true,
  };
  const spaceInput = { id, includeAccessLevels: true, includePermissions: true };
  await Promise.all([Api.companies.getWorkMapQuery(workMapInput), Api.spaces.getQuery(spaceInput)]);
  return { workMapInput, spaceInput };
}

// Editing permissions can change while the user is away from the map.
export async function loadWorkMapSettings(spaceId?: string): Promise<WorkMapsGetSettingsInput> {
  const settingsInput = { ...(spaceId && { spaceId }), includePinnedKpis: false };
  await queryClient.fetchQuery(Api.work_maps.getSettingsQueryOptions(settingsInput));
  return settingsInput;
}
