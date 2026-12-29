import * as AdminApi from "@/ee/admin_api";
import { useMutation, useQueryClient } from "@tanstack/react-query";

export function useUpdateSecurityLimits() {
  const client = useQueryClient();
  const key = AdminApi.getSecurityLimitsQueryKey({});

  return useMutation({
    ...AdminApi.updateSecurityLimitsMutationOptions(),
    onSuccess: async (result) => {
      await client.cancelQueries({ queryKey: key, exact: true });
      client.setQueryData(key, result);
    },
  });
}
