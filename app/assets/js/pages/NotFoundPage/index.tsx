import * as Pages from "@/components/Pages";
import { PageModule } from "@/routes/types";
import React from "react";
import { ErrorPage } from "turboui";
import { useLocation } from "react-router";
import { desktopDestination } from "@/features/desktopLinks";
import { useOptionalPaths } from "@/routes/paths";

export default { name: "NotFoundPage", loader: Pages.emptyLoader, Page } as PageModule;

function Page() {
  const paths = useOptionalPaths();
  const { pathname, search, hash } = useLocation();
  const destination = window.appConfig?.desktop && desktopDestination(pathname + search + hash);
  const switchAccountPath = destination
    ? new URL("/desktop/accounts?" + new URLSearchParams({ destination: destination.path }), window.location.origin)
        .href
    : undefined;

  return <ErrorPage status={404} homePath={paths?.homePath()} switchAccountPath={switchAccountPath} />;
}
