import React from "react";
import { useQuery } from "@tanstack/react-query";
import { Navigate, useLocation, useNavigationType, useSearchParams } from "react-router";
import { CompanyKpisPage } from "turboui";
import Api from "@/api";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { workMapV2Enabled } from "@/hooks/useWorkMapV2Enabled";
import { compareIds, Paths, usePaths } from "@/routes/paths";
import { redirectIfFeatureNotEnabled } from "@/routes/redirectUtils";
import type { PageModule } from "@/routes/types";
import { scopeCompanyQuery } from "@/models/companies/companyQueryContext";
import { useCompanyLoaderData, useCompanyLoaderInputs } from "@/routes/useCompanyLoaderData";
import { PAGE_SIZE, readIndexParams } from "./filters";

async function loader({ params, request }: { params: { companyId: string }; request: Request }) {
  await redirectIfFeatureNotEnabled(request, {
    feature: "work_map_v2",
    path: Paths.companyWorkMapPath(params.companyId),
  });
  return null;
}

function Page() {
  const { company, billingAccessState } = useCompanyLoaderData();
  const paths = usePaths();
  return workMapV2Enabled(company) ? (
    <Index key={company.id} readOnly={billingAccessState?.accessState === "read_only"} />
  ) : (
    <Navigate to={paths.workMapPath()} replace />
  );
}

function Index({ readOnly }: { readOnly: boolean }) {
  const paths = usePaths();
  const { context } = useCompanyLoaderInputs();
  const formattedTimePreferences = useFormattedTimePreferences();
  const [params, setParams] = useSearchParams();
  const { query, space, goal, page, input } = readIndexParams(params);
  const [searchText, setSearchText] = React.useState(query);
  const timer = React.useRef<number>();
  const location = useLocation();
  const navigationType = useNavigationType();

  React.useEffect(() => () => window.clearTimeout(timer.current), []);
  React.useEffect(() => {
    if (navigationType === "POP") {
      window.clearTimeout(timer.current);
      setSearchText(query);
    }
  }, [location.key, navigationType, query]);

  const results = useQuery(scopeCompanyQuery(Api.kpis.listCompanyKpisQueryOptions(input), context));
  const spaces = useQuery(scopeCompanyQuery(Api.spaces.listQueryOptions({ includePermissions: true }), context));
  const [goalFilterOpened, setGoalFilterOpened] = React.useState(false);
  const goalOptions = scopeCompanyQuery(Api.goals.listQueryOptions({}), context);
  const goals = useQuery({
    ...goalOptions,
    enabled: () => goalOptions.enabled() && (goalFilterOpened || Boolean(input.activeGoalId)),
  });
  const failedOptions = [spaces, goals].filter((options) => options.isError);
  const lastPage = Math.max(1, Math.ceil((results.data?.totalCount ?? 0) / PAGE_SIZE));

  function update(field: "q" | "space" | "goal" | "page", value: string) {
    window.clearTimeout(timer.current);
    const next = new URLSearchParams(params);

    if (searchText) next.set("q", searchText);
    else next.delete("q");

    if (field !== "page") next.delete("page");

    if (value && !(field === "page" && value === "1")) next.set(field, value);
    else next.delete(field);

    setParams(next, { replace: field === "q" });
  }

  if (results.isSuccess && page > lastPage) {
    const next = new URLSearchParams(params);
    if (lastPage === 1) next.delete("page");
    else next.set("page", String(lastPage));
    return <Navigate replace to={{ search: next.toString() }} />;
  }

  const visibleSpaces = spaces.data?.spaces ?? [];
  const activeGoals = (goals.data?.goals ?? []).filter((g) => !g.isClosed && g.targets?.some((target) => target.kpiId));
  const writableSpaces = readOnly || !spaces.isSuccess ? [] : visibleSpaces.filter((s) => s.permissions?.canEdit);

  return (
    <CompanyKpisPage
      workMapPath={paths.workMapPath()}
      kpiPath={(kpi) => paths.spaceKpiPath(kpi.spaceId, kpi.id)}
      goalPath={(id) => paths.goalPath(id)}
      formattedTimePreferences={formattedTimePreferences}
      spaces={visibleSpaces}
      createSpaces={writableSpaces.map((s) => ({
        id: s.id,
        name: s.name,
        path: paths.spaceKpisPath(s.id) + "?new=true",
      }))}
      goals={activeGoals}
      onOpenGoals={() => setGoalFilterOpened(true)}
      retryOptions={failedOptions.length ? () => failedOptions.forEach((options) => void options.refetch()) : undefined}
      query={searchText}
      space={visibleSpaces.find((s) => compareIds(s.id, space))?.id ?? space}
      goal={activeGoals.find((g) => compareIds(g.id, goal))?.id ?? goal}
      onQueryChange={(value) => {
        setSearchText(value);
        window.clearTimeout(timer.current);
        timer.current = window.setTimeout(() => update("q", value), 200);
      }}
      onSpaceChange={(value) => update("space", value)}
      onGoalChange={(value) => update("goal", value)}
      onClear={() => {
        window.clearTimeout(timer.current);
        setSearchText("");
        setParams({});
      }}
      page={page}
      lastPage={lastPage}
      onPageChange={(value) => update("page", String(value))}
      results={results.data}
      loading={searchText.trim() !== query.trim() || results.isPending}
      error={results.isError}
      retry={() => void results.refetch()}
    />
  );
}

export default {
  name: "CompanyKpisPage",
  Page,
  loader,
  shouldRevalidate: ({ currentUrl, nextUrl, defaultShouldRevalidate }) =>
    currentUrl.pathname === nextUrl.pathname && currentUrl.search !== nextUrl.search ? false : defaultShouldRevalidate,
} satisfies PageModule;
