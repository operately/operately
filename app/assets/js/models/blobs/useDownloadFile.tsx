import { useCallback } from "react";
import { useFileDownloadMutation } from "./useFileDownloadMutation";

export function useDownloadFile(fileUrl: string, fileName: string) {
  const { mutate, isPending, error } = useFileDownloadMutation();
  const handleDownload = useCallback(() => mutate({ fileUrl, fileName }), [mutate, fileUrl, fileName]);

  return [handleDownload, { loading: isPending, error }] as const;
}
