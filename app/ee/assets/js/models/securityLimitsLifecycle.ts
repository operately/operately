import * as AdminApi from "@/ee/admin_api";
import { useMutation, useQueryClient } from "@tanstack/react-query";

export function useUpdateSecurityLimits() {
  const client = useQueryClient();
  const key = AdminApi.getSecurityLimitsQueryKey({});

  return useMutation({
    ...AdminApi.updateSecurityLimitsMutationOptions(),
    // Keep the draft visible, but fetch the current version on the next visit.
    onError: () => client.invalidateQueries({ queryKey: key, exact: true, refetchType: "none" }),
    onSuccess: async (result) => {
      await client.cancelQueries({ queryKey: key, exact: true });
      client.setQueryData(key, result);
    },
  });
}
