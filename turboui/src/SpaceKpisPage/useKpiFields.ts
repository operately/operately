import React from "react";

import type { SpaceKpisPage } from "./types";

interface Values {
  name: string;
  unit: string;
  cadence: SpaceKpisPage.Cadence;
  champion: SpaceKpisPage.Person | null;
}

export interface KpiFields extends Values {
  update: (changes: Partial<Values>) => Promise<void>;
}

function valuesOf(kpi: SpaceKpisPage.Kpi): Values {
  return { name: kpi.name, unit: kpi.unit, cadence: kpi.cadence, champion: kpi.champion };
}

// The page title and sidebar share optimistic values so each edit sees the
// latest fields and can roll back if the mutation fails.
export function useKpiFields(
  kpi: SpaceKpisPage.Kpi | null,
  onEditKpi: (input: SpaceKpisPage.EditKpiInput) => Promise<SpaceKpisPage.MutationResult>,
): KpiFields | null {
  const [values, setValues] = React.useState<Values | null>(() => (kpi ? valuesOf(kpi) : null));

  React.useEffect(() => {
    setValues(kpi ? valuesOf(kpi) : null);
  }, [kpi?.id, kpi?.name, kpi?.unit, kpi?.cadence, kpi?.champion]);

  if (!kpi || !values) return null;

  const update = async (changes: Partial<Values>) => {
    const previous = values;
    const next = { ...values, ...changes };
    setValues(next);

    const input: SpaceKpisPage.EditKpiInput = {
      id: kpi.id,
      name: next.name,
      unit: next.unit,
      cadence: next.cadence,
    };
    if (changes.champion !== undefined) input.championId = changes.champion?.id ?? null;

    const result = await onEditKpi(input);
    if (!result.success) setValues(previous);
  };

  return { ...values, update };
}
