import { useMutation } from "@tanstack/react-query";
import i18n from "@/i18n";
import { showErrorToast } from "turboui";

import { downloadFile } from "./downloadFile";

export function useFileDownloadMutation() {
  return useMutation({
    mutationFn: downloadFile,
    networkMode: "always",
    retry: false,
    onError: () => {
      showErrorToast(i18n.t("Download failed"), i18n.t("Please try again."));
    },
  });
}
