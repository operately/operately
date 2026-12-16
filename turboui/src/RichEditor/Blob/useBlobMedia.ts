import type { Node } from "@tiptap/pm/model";
import React from "react";

export const DeferMedia = React.createContext(false);

export function shouldDeferMedia(doc: Node | undefined) {
  let count = 0;
  doc?.descendants((node) => {
    if (node.type.name === "blob" && /^(image|video)\//.test(node.attrs.filetype)) count++;
    return count < 4;
  });
  return count >= 4;
}

type MediaAttrs = { width?: number | null; height?: number | null; filetype?: string | null };

export function useBlobMedia<T extends HTMLImageElement | HTMLVideoElement>(
  src: string,
  attrs: MediaAttrs,
  thumbnail = false,
) {
  const defer = React.useContext(DeferMedia);
  const ref = React.useRef<T>(null);
  // Editing across the threshold must not resize media already on screen.
  const [reserveSpace] = React.useState(defer);
  const [ready, setReady] = React.useState(!defer || typeof IntersectionObserver === "undefined");

  React.useEffect(() => {
    if (ready || !ref.current) return;
    if (!defer) {
      setReady(true);
      return;
    }

    // scrollMargin also extends the preload area inside scrolling panels.
    const margin =
      "scrollMargin" in IntersectionObserver.prototype ? { scrollMargin: "500px" } : { rootMargin: "500px" };
    const observer = new IntersectionObserver((entries) => {
      if (entries.some((entry) => entry.isIntersecting)) setReady(true);
    }, margin);
    observer.observe(ref.current);
    return () => observer.disconnect();
  }, [defer, ready]);

  return { ref, src: ready ? src : undefined, style: mediaSize(attrs, thumbnail, reserveSpace) };
}

function mediaSize(
  { width, height, filetype }: MediaAttrs,
  thumbnail: boolean,
  reserveSpace: boolean,
): React.CSSProperties | undefined {
  const backgroundColor = "var(--color-surface-dimmed)";
  if (thumbnail)
    return reserveSpace ? { width: "8rem", height: "5rem", objectFit: "contain", backgroundColor } : undefined;

  const video = filetype?.startsWith("video/");
  if (width && height && width > 0 && height > 0) {
    return { width: video ? 640 : width, aspectRatio: `${width} / ${height}`, objectFit: "contain", backgroundColor };
  }

  // Older documents lack dimensions. Keep the same frame after loading so text below it stays put.
  if (!reserveSpace) return undefined;
  return {
    width: video ? 640 : 800,
    aspectRatio: video ? "4 / 3" : "8 / 5",
    objectFit: "scale-down",
    backgroundColor,
  };
}
