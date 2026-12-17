import Api, {
  type Space,
  type WorkMapItem,
  type WorkMapsGetSettingsResult,
  type WorkMapsGetSettingsInput,
} from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { loadCompanyWorkMap, loadSpaceWorkMap, loadWorkMapSettings } from "@/models/workMap/loadHierarchy";
import { assertPresent } from "@/utils/assertions";

interface LoadedData {
  workMap: WorkMapItem[];
  space: Space | undefined;
  settings: WorkMapsGetSettingsResult;
  settingsInput: WorkMapsGetSettingsInput;
}

type LoaderArgs = { params: { id?: string } };

export function preload({ params }: LoaderArgs) {
  return params.id ? loadSpaceWorkMap(params.id) : loadCompanyWorkMap();
}

export async function loader({ params }: LoaderArgs) {
  const [inputs, settingsQueryInput] = await Promise.all([preload({ params }), loadWorkMapSettings(params.id)]);
  return { ...inputs, settingsQueryInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData(): LoadedData | null {
  const { workMapInput, spaceInput, settingsQueryInput } = Pages.useLoadedData<LoaderResult>();
  const workMapQuery = useLoadedQuery(Api.companies.getWorkMapQueryOptions(workMapInput));
  const settingsQuery = useLoadedQuery(Api.work_maps.getSettingsQueryOptions(settingsQueryInput));
  const spaceQuery = useLoadedQuery({
    ...Api.spaces.getQueryOptions(spaceInput ?? { id: "" }),
    enabled: spaceInput !== null,
  });

  if (settingsQuery.isPending || workMapQuery.isPending || (spaceInput && spaceQuery.isPending)) return null;

  const workMapData = workMapQuery.data;
  const spaceData = spaceQuery.data;
  assertPresent(workMapData, "Work Map data is unavailable");
  if (spaceInput) assertPresent(spaceData?.space, `Work Map space is unavailable for space "${spaceInput.id}"`);

  assertPresent(settingsQuery.data, "Work Map settings unavailable");
  const settingsInput = settingsQueryInput.spaceId ? { spaceId: settingsQueryInput.spaceId } : {};

  return { settingsInput, settings: settingsQuery.data, workMap: workMapData.workMap, space: spaceData?.space };
}
