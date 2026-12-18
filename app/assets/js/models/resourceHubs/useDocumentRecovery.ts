import { useMutation, useQuery } from "@tanstack/react-query";
import axios from "axios";
import Api, { type DocumentsGetRecoveryInput } from "@/api";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { idWithoutComments } from "@/routes/paths";

export function useDocumentRecovery(input: DocumentsGetRecoveryInput, base: string) {
  const me = useMe();
  const formattedTimePreferences = useFormattedTimePreferences();
  const copy = useQuery({
    ...Api.documents.getRecoveryQueryOptions(input),
    gcTime: 0,
    networkMode: "always",
    refetchOnWindowFocus: false,
    refetchOnReconnect: (query) => query.state.status === "error",
    refetchInterval: (query) => (query.state.status === "error" ? 15_000 : false),
  });
  const { mutateAsync } = useMutation({
    ...Api.documents.saveRecoveryMutationOptions(),
    networkMode: "always",
    gcTime: 0,
  });

  // A retry with no data goes back to pending. Keep the editor and any offline edits mounted.
  if (!copy.isFetched || !me?.id) return null;

  const target = input.documentId
    ? `edit:${input.documentId}`
    : `new:${idWithoutComments(input.resourceHubId ?? "")}:${input.folderId ?? "root"}`;

  return {
    key: `${idWithoutComments(me.id)}:${target}`,
    base,
    formattedTimePreferences,
    readFailed: !copy.isSuccess,
    snapshot: copy.data?.snapshot ?? null,
    revision: copy.data?.revision ?? null,
    updatedAt: copy.data?.updatedAt ?? null,
    async save(snapshot: string | null, revision: string | null) {
      try {
        return await mutateAsync({ ...input, snapshot, revision });
      } catch (error) {
        if (!axios.isAxiosError(error) || error.response?.data?.details?.reason !== "stale_revision") throw error;

        // A failed refetch can still carry the cached copy. Wait for the query's next successful read.
        const latest = await copy.refetch();
        return { conflict: latest.isSuccess ? latest.data : null };
      }
    },
  };
}
