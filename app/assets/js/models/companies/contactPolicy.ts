import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import Api from "@/api";

export const contactDetailsAnchor = "contact-details";

export function useContactPolicy(enabled = true) {
  return useQuery({ ...Api.companies.getContactPolicyQueryOptions({}), enabled });
}

export function useContactPolicyStatuses(enabled = true) {
  return useQuery({ ...Api.companies.listContactPolicyStatusesQueryOptions({}), enabled });
}

export function useSaveContactPolicy() {
  const client = useQueryClient();
  const queryKey = Api.companies.getContactPolicyQueryKey({});
  const statusesKey = Api.companies.listContactPolicyStatusesQueryKey({});

  return useMutation({
    ...Api.companies.updateContactPolicyMutationOptions(),
    onSuccess: async (policy) => {
      await client.cancelQueries({ queryKey });
      client.setQueryData(queryKey, policy);
      void client.invalidateQueries({ queryKey: statusesKey });
    },
  });
}
