import { useState } from "react";
import { downloadFile } from "./downloadFile";

export function useDownloadFile(fileUrl: string, fileName: string) {
  const [initiated, setInitiated] = useState(false);
  const [error, setError] = useState<Error | null>(null);

  const handleDownload = () => {
    setError(null);
    setInitiated(false);
    try {
      downloadFile(fileUrl, fileName);
      setInitiated(true);
    } catch (e) {
      setError(e instanceof Error ? e : new Error(String(e)));
    }
  };

  // Native downloads have no browser API for tracking completion.
  return [handleDownload, { loading: false, initiated, error }] as const;
}
