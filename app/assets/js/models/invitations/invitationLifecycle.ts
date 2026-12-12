import Api, { ApiClient } from "@/api";
import { assertPresent } from "@/utils/assertions";
import { hashKey, useMutation, useQueryClient, type QueryClient } from "@tanstack/react-query";
import { companyInviteLinkQueryKeyPrefix, companyInviteLinkQueryOptions } from "./invitationQueries";

function companyInviteLinkQueryPrefixes() {
  return [
    companyInviteLinkQueryKeyPrefix(),
    Api.invitations.getInviteLinkAvailabilityQueryKeyPrefix(),
    Api.invitations.getInviteLinkByTokenQueryKeyPrefix(),
  ];
}

function invalidateCompanyInviteLinkQueries(client: QueryClient, queryKeys = companyInviteLinkQueryPrefixes()) {
  return Promise.all(queryKeys.map((queryKey) => client.invalidateQueries({ queryKey })));
}

export function useUpdateCompanyInviteLink() {
  const client = useQueryClient();
  const { queryKey } = companyInviteLinkQueryOptions({});
  const queryPrefixes = companyInviteLinkQueryPrefixes();
  const scopeId = hashKey(queryKey);
  const options = Api.invitations.updateCompanyInviteLinkMutationOptions();
  const save = options.mutationFn;
  assertPresent(save, "Missing company invite link update mutation");

  return useMutation({
    ...options,
    // Domain saves replace the full list. Apply overlapping edits and clears in order.
    scope: { id: scopeId },
    mutationFn: (input, context) => {
      if (hashKey(companyInviteLinkQueryOptions({}).queryKey) === scopeId) return save(input, context);

      // Navigation can change the default headers while an update is queued.
      const [, basePath, headers] = queryKey;
      const scopedApi = new ApiClient();
      scopedApi.setBasePath(basePath);
      scopedApi.setHeaders(headers);
      return scopedApi.apiNamespaceInvitations.updateCompanyInviteLink(input);
    },
    onSuccess: ({ inviteLink }) => {
      if (inviteLink) client.setQueryData(queryKey, { inviteLink });
      return invalidateCompanyInviteLinkQueries(client, queryPrefixes);
    },
  });
}

export function useResetCompanyInviteLink() {
  const client = useQueryClient();

  return useMutation({
    ...Api.invitations.resetCompanyInviteLinkMutationOptions(),
    onSuccess: ({ inviteLink }) => {
      if (inviteLink) client.setQueryData(companyInviteLinkQueryOptions({}).queryKey, () => ({ inviteLink }));
      return invalidateCompanyInviteLinkQueries(client);
    },
  });
}

// Both join flows leave the app with a full-page login or company redirect.
export function useJoinCompany() {
  return useMutation(Api.joinCompanyMutationOptions());
}

export function useJoinCompanyViaInviteLink() {
  return useMutation(Api.invitations.joinCompanyViaInviteLinkMutationOptions());
}
