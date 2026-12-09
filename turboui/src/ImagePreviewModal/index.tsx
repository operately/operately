import React from "react";
import { createPortal } from "react-dom";
import { useTranslation } from "react-i18next";

import { UnstyledButton } from "../Button/UnstalyedButton";
import { useEmbedding, useEmbeddedOverlay } from "../Embedding";
import { IconX } from "../icons";
import { useFocusTrap } from "../utils/useFocusTrap";

let imagePreviewScrollLockCount = 0;
let imagePreviewPreviousBodyOverflow: string | null = null;

export function ImagePreviewModal({
  isOpen,
  onClose,
  src,
  title,
  alt,
}: {
  isOpen: boolean;
  onClose: () => void;
  src: string;
  title?: string;
  alt?: string;
}) {
  const { t } = useTranslation();
  const embedding = useEmbedding();
  const overlayRef = React.useRef<HTMLDivElement>(null);
  useEmbeddedOverlay(isOpen, onClose, overlayRef);
  useFocusTrap(overlayRef, isOpen && !embedding);

  React.useEffect(() => {
    if (!isOpen || embedding || typeof document === "undefined") return;

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape" && !event.defaultPrevented) {
        event.preventDefault();
        onClose();
      }
    };

    const unlockBodyScroll = lockBodyScroll();
    // Claim Escape before document listeners belonging to lower UI layers, such as a task slide-in.
    document.addEventListener("keydown", handleKeyDown, { capture: true });

    return () => {
      unlockBodyScroll();
      document.removeEventListener("keydown", handleKeyDown, { capture: true });
    };
  }, [isOpen, onClose, embedding]);

  if (!isOpen || typeof document === "undefined") return null;

  return createPortal(
    <div
      ref={overlayRef}
      className="fixed inset-0 z-[1000] flex items-center justify-center bg-black/80 p-4"
      role="dialog"
      aria-modal="true"
      aria-label={title || alt || t("Image preview")}
      onClick={onClose}
    >
      <div
        className="relative flex h-[90vh] w-[90vw] flex-col overflow-hidden rounded-lg bg-surface-base shadow-xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex min-h-12 items-center justify-between border-b border-surface-outline px-4">
          <div className="min-w-0 truncate text-sm font-medium text-content-accent">{title || alt}</div>
          <UnstyledButton
            type="button"
            className="rounded-full p-1 text-content-subtle transition-colors hover:bg-surface-highlight hover:text-content-base"
            onClick={onClose}
            ariaLabel={t("Close image preview")}
          >
            <IconX size={20} />
          </UnstyledButton>
        </div>

        <div className="flex min-h-0 flex-1 items-center justify-center bg-surface-dimmed p-4">
          <img src={src} alt={alt || ""} title={title} className="max-h-full max-w-full object-contain" />
        </div>
      </div>
    </div>,
    embedding?.portalContainer ?? document.body,
  );
}

function lockBodyScroll() {
  if (imagePreviewScrollLockCount === 0) {
    imagePreviewPreviousBodyOverflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
  }

  imagePreviewScrollLockCount += 1;

  return () => {
    imagePreviewScrollLockCount = Math.max(0, imagePreviewScrollLockCount - 1);

    if (imagePreviewScrollLockCount === 0) {
      document.body.style.overflow = imagePreviewPreviousBodyOverflow || "";
      imagePreviewPreviousBodyOverflow = null;
    }
  };
}
