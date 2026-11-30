import Api from "@/api";
import axios, { AxiosError } from "axios";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useCallback } from "react";
import { useNotificationRefreshSignal, useUnreadNotificationCount } from "@/signals";
import { invalidateNotificationQueries } from "./notificationLifecycle";

export function useUnreadCount() {
  const client = useQueryClient();
  const { data } = useQuery({
    ...Api.notifications.getUnreadCountQueryOptions({}),
    retry: (failureCount, error) =>
      failureCount < 2 &&
      axios.isAxiosError(error) &&
      !axios.isCancel(error) &&
      error.code === AxiosError.ERR_NETWORK &&
      !error.response,
    retryDelay: (failureCount) => (failureCount + 1) * 1000,
  });
  const refresh = useCallback(() => {
    void invalidateNotificationQueries(client);
  }, [client]);

  // Also invalidate the list while the notifications page is unmounted.
  useUnreadNotificationCount(refresh);
  useNotificationRefreshSignal(refresh);

  return data?.unread ?? 0;
}
