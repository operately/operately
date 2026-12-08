import React from "react";
import { useTranslation } from "react-i18next";
import { Link } from "../Link";

export function KpiReadingSource({ source }: { source?: { name: string; href: string } }) {
  const { t } = useTranslation();

  return (
    <div className="flex flex-wrap items-baseline gap-x-1 text-xs text-content-dimmed">
      {t("Source KPI")}
      {source && (
        <Link to={source.href} target="_blank">
          {source.name}
        </Link>
      )}
    </div>
  );
}
