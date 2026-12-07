export interface DownloadFileInput {
  fileUrl: string;
  fileName: string;
}

export async function downloadFile({ fileUrl, fileName }: DownloadFileInput): Promise<void> {
  const response = await fetch(fileUrl);
  if (!response.ok) {
    throw new Error(`File download failed with HTTP status ${response.status}`);
  }

  const blob = await response.blob();
  const objectUrl = URL.createObjectURL(blob);

  try {
    const anchor = document.createElement("a");
    anchor.href = objectUrl;
    anchor.download = fileName;
    anchor.click();
  } finally {
    URL.revokeObjectURL(objectUrl);
  }
}
