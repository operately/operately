export function downloadFile(fileUrl: string, fileName: string): void {
  const url = new URL(fileUrl, window.location.href);
  url.searchParams.set("disposition", "attachment");
  url.searchParams.set("filename", fileName);

  const anchor = document.createElement("a");
  anchor.href = url.toString();
  document.body.appendChild(anchor);
  try {
    anchor.click();
  } finally {
    anchor.remove();
  }
}
