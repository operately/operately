import React from "react";
import { useQuery } from "@tanstack/react-query";
import { useLocation, useParams } from "react-router";

import { routeLanguageQueryOptions } from "@/i18n/routeLanguageQuery";
import { LanguageBoundary } from "./LanguageBoundary";

/** Language for routes that render outside the company layout, including its error boundary. */
export function RouteLanguageProvider({
  children,
  accountOnly = false,
}: React.PropsWithChildren<{ accountOnly?: boolean }>) {
  const location = useLocation();
  const params = useParams();
  const companyId = accountOnly ? undefined : params.companyId;

  // Tabs and filters share the page's language; changing them must not hide its content.
  const options = React.useMemo(
    () => routeLanguageQueryOptions(companyId, location.pathname),
    [companyId, location.pathname],
  );

  const query = useQuery(options);
  const language = query.isError ? "en" : query.data?.language;

  return <LanguageBoundary language={query.isFetchedAfterMount ? language : undefined}>{children}</LanguageBoundary>;
}
