const MAX_THUMBNAIL_SIZE = 100;
const FRAME_TIMEOUT_MS = 5000;

export async function createVideoThumbnail(file: File): Promise<File | undefined> {
  const video = document.createElement("video");
  const url = URL.createObjectURL(file);

  try {
    if (!(await loadFirstFrame(video, url))) return undefined;

    const thumbnail = await encodeFrame(video);
    if (!thumbnail) return undefined;

    return new File([thumbnail], `${file.name}.jpg`, { type: thumbnail.type });
  } catch {
    // The original upload can proceed if the browser cannot capture a frame.
    return undefined;
  } finally {
    video.removeAttribute("src");
    video.load();
    URL.revokeObjectURL(url);
  }
}

function loadFirstFrame(video: HTMLVideoElement, url: string): Promise<boolean> {
  return new Promise((resolve) => {
    const finish = (loaded: boolean) => {
      window.clearTimeout(timeout);
      video.onloadeddata = null;
      video.onerror = null;
      resolve(loaded);
    };

    const timeout = window.setTimeout(() => finish(false), FRAME_TIMEOUT_MS);
    video.preload = "auto";
    video.onloadeddata = () => finish(true);
    video.onerror = () => finish(false);
    video.src = url;
  });
}

function encodeFrame(video: HTMLVideoElement): Promise<Blob | null> {
  const { videoWidth, videoHeight } = video;
  if (!videoWidth || !videoHeight) return Promise.resolve(null);

  const scale = Math.min(1, MAX_THUMBNAIL_SIZE / Math.max(videoWidth, videoHeight));
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.round(videoWidth * scale));
  canvas.height = Math.max(1, Math.round(videoHeight * scale));

  const context = canvas.getContext("2d");
  if (!context) return Promise.resolve(null);

  context.drawImage(video, 0, 0, canvas.width, canvas.height);
  return new Promise((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.8));
}
