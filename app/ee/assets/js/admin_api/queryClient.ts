import { queryClient } from "@/api/queryClient";
import { isUnauthorizedError } from "@/utils/unauthorized";

export { queryClient };
export const ADMIN_API_BASE_PATH = "/admin/api/v1";

// Polling or refocusing an open tab must not turn one denial into repeated admin access attempts.
queryClient.setQueryDefaults(["operately-api", ADMIN_API_BASE_PATH], {
  enabled: ({ state }) => !isUnauthorizedError(state.error),
});
