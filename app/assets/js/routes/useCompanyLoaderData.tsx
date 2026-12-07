import { useRouteLoaderData } from "react-router";
import {
  useCompanyLayoutQueries,
  useCompanyLayoutState,
  useRefreshCompanyLayout,
} from "@/models/companies/companyLayoutQueries";
import type { CompanyLoaderResult } from "./companyLoader";
import React from "react";
import { ContentListSkeleton } from "turboui";

export function useCompanyLoaderInputs() {
  return useRouteLoaderData("companyRoot") as CompanyLoaderResult;
}

export function CompanyDataBoundary({ children }: React.PropsWithChildren) {
  const companyLayout = useCompanyLayoutState(useCompanyLoaderInputs());
  if (!companyLayout) return <ContentListSkeleton />;

  return <>{children}</>;
}

export function useCompanyLoaderData() {
  return useCompanyLayoutQueries(useCompanyLoaderInputs());
}

export function useRefreshCompanyLoader() {
  return useRefreshCompanyLayout(useCompanyLoaderInputs());
}
