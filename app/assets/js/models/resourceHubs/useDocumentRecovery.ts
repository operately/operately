import { useMutation, useQuery } from "@tanstack/react-query";
import Api, { type DocumentsGetRecoveryInput } from "@/api";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { idWithoutComments } from "@/routes/paths";

export function useDocumentRecovery(input: DocumentsGetRecoveryInput, base: string) {
  const me = useMe();
  const copy = useQuery({
    ...Api.documents.getRecoveryQueryOptions(input),
    gcTime: 0,
    networkMode: "always",
    refetchOnWindowFocus: false,
    refetchOnReconnect: false,
  });
  const { mutateAsync } = useMutation({
    ...Api.documents.saveRecoveryMutationOptions(),
    networkMode: "always",
    gcTime: 0,
  });

  if (copy.isPending || !me?.id) return null;

  const target = input.documentId
    ? `edit:${input.documentId}`
    : `new:${idWithoutComments(input.resourceHubId ?? "")}:${input.folderId ?? "root"}`;

  return {
    key: `${idWithoutComments(me.id)}:${target}`,
    base,
    snapshot: copy.data?.snapshot ?? null,
    revision: copy.data?.revision ?? null,
    async save(snapshot: string | null, revision: string | null) {
      const result = await mutateAsync({ ...input, snapshot, revision });
      return result.revision;
    },
  };
}
