import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import Api from "@/api";

export function useMyProfilePolicy(enabled: boolean) {
  return useQuery({ ...Api.companies.getMyProfilePolicyQueryOptions({}), enabled });
}

export function useProfilePolicySettings() {
  return useQuery(Api.companies.getProfilePolicySettingsQueryOptions({}));
}

export function useSaveProfilePolicy() {
  const client = useQueryClient();
  const keys = [Api.companies.getMyProfilePolicyQueryKey({}), Api.companies.getProfilePolicySettingsQueryKey({})];

  return useMutation({
    ...Api.companies.updateProfilePolicyMutationOptions(),
    onSuccess: () => Promise.all(keys.map((queryKey) => client.invalidateQueries({ queryKey }))),
  });
}
