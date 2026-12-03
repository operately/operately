import { workMapV2Enabled, useWorkMapV2Enabled } from "@/hooks/useWorkMapV2Enabled";
import { fetchCompany } from "@/models/companies/companyLayoutQueries";
import Api from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";

export async function loader({ params }) {
  const queryInput = {
    id: params.id,
    includeSpace: true,
    includeChampion: true,
    includeReviewer: true,
    includePermissions: true,
    includeUnreadNotifications: true,
    includeLastCheckIn: true,
    includeAccessLevels: true,
    includePrivacy: true,
    includeRetrospective: true,
    includeChecklist: true,
    includeProjects: true,
    includeMarkdown: true,
    includeKpiTargets: workMapV2Enabled(await fetchCompany()),
  };

  await Api.goals.getQuery(queryInput);
  return { queryInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData() {
  const { queryInput } = Pages.useLoadedData<LoaderResult>();
  const includeKpiTargets = useWorkMapV2Enabled();
  const { data, isPending } = useLoadedQuery(Api.goals.getQueryOptions({ ...queryInput, includeKpiTargets }));

  if (isPending) return { markdown: null };

  if (data?.markdown == null) {
    throw new Error(`Markdown is unavailable for goal "${queryInput.id}"`);
  }

  return { markdown: data.markdown };
}
