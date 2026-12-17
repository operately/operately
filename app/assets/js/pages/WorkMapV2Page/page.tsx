import React from "react";
import { useTranslation } from "react-i18next";
import { useSearchParams } from "react-router";
import { builtInWorkMapView, ContentListSkeleton, WorkMapV2Page } from "turboui";

import { useMe } from "@/contexts/CurrentCompanyContext";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useSaveWorkMapDefaultView } from "@/models/workMap";
import { useOrganization } from "./useOrganization";
import { useKpiStrip } from "./useKpiStrip";
import { useCreation } from "./useCreation";
import { useItemEditing } from "./useItemEditing";
import { usePaths } from "@/routes/paths";
import { useCompanyLoaderData, useCompanyLoaderInputs } from "@/routes/useCompanyLoaderData";
import { readView, writeView, clearViewParams, normalizeColumns } from "./viewParams";
import { readFilters } from "./filters";
import { useLoadedData } from "./loader";

export function Page() {
  const { companyId } = useCompanyLoaderInputs();
  const me = useMe();
  const data = useLoadedData();
  if (!data || !me) return <ContentListSkeleton />;
  return <ReadyPage key={data.space?.id ?? companyId} data={data} viewerId={me.id} />;
}

function ReadyPage({ data, viewerId }: { data: NonNullable<ReturnType<typeof useLoadedData>>; viewerId: string }) {
  const { t } = useTranslation();
  const paths = usePaths();
  const { company } = useCompanyLoaderData();
  const [search, setSearch] = useSearchParams();
  const formattedTimePreferences = useFormattedTimePreferences();

  const { workMap, space, settings, settingsInput } = data;

  const scopeName = space?.name ?? company.name;
  const defaultView = useSaveWorkMapDefaultView(scopeName);
  const organization = useOrganization(settings, settingsInput);
  const itemEditing = useItemEditing(settings);
  const { creation, items } = useCreation(workMap, company, space);
  const builtIn = builtInWorkMapView(Boolean(space));
  const defaults = { ...builtIn, ...settings.defaultView };
  defaults.columns = normalizeColumns(defaults.columns);
  const view = readView(search, defaults, readFilters(search));

  const kpis = useKpiStrip(space, settings.canEdit, view.showKpis);

  return (
    <WorkMapV2Page
      viewerId={viewerId}
      title={space ? t("Work Map") : t("{{company}} Work Map", { company: company.name })}
      space={space ? { id: space.id, name: space.name, href: paths.spacePath(space.id) } : undefined}
      items={items}
      kpis={kpis}
      creation={creation}
      itemEditing={itemEditing}
      organization={organization}
      view={view}
      defaultFilters={defaults.filters}
      onViewChange={(next) => {
        const params = writeView(search, next, defaults);
        if (params.toString() !== search.toString()) setSearch(params);
      }}
      adjusted={writeView(new URLSearchParams(), view, defaults).size > 0}
      onReset={() => setSearch(clearViewParams(search))}
      scopeName={scopeName}
      orderedItemIds={settings.orderedItemIds}
      saving={defaultView.saving}
      onSaveDefault={settings.canEdit ? () => defaultView.save(settingsInput, view) : undefined}
      formattedTimePreferences={formattedTimePreferences}
    />
  );
}
