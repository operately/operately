import React from "react";
import { useTranslation } from "react-i18next";

import { Avatar } from "../Avatar";
import { CommentSection } from "../CommentSection";
import { FormattedTime } from "../FormattedTime";
import { ImagePreviewModal } from "../ImagePreviewModal";
import { calculateImageRatio, ImageWithPlaceholder } from "../ImageWithPlaceholder";
import { DimmedActionLink, DimmedLink } from "../Link";
import { Page } from "../Page";
import { Reactions } from "../Reactions";
import RichContent, { isContentEmpty } from "../RichContent";
import { DeleteResourceConfirmModal } from "../ResourceHub/DeleteResourceConfirmModal";
import { Spacer } from "../Spacer";
import { CurrentSubscriptions } from "../Subscriptions";
import { TextSeparator } from "../TextSeparator";

import type { FilePage as FilePageNS } from "./types";

export function FilePage(props: FilePageNS.Props) {
  const mime = props.blob.contentType?.split(";")[0]?.trim().toLowerCase();
  const isPdf = mime?.includes("pdf") ?? false;
  const hasPdfFilename =
    (!mime || mime === "application/octet-stream") && props.filename.toLowerCase().endsWith(".pdf");
  const downloadOnly = props.blob.storageType === "local" && (isPdf || hasPdfFilename);
  const hasDescription = props.description != null && !isContentEmpty(props.description);
  const previewImage = props.previewImagesInApp && mime?.startsWith("image/");

  return (
    <Page
      title={props.pageTitle}
      size="medium"
      navigation={props.navigation}
      options={props.options}
      testId={props.testId ?? "file-page"}
    >
      <div className="px-12 py-10">
        <Title {...props} />

        {!downloadOnly && (
          <>
            <Preview title={props.title} blob={props.blob} isPdf={isPdf} />
            <Spacer size={1} />
          </>
        )}

        <FileInfo
          filename={props.filename}
          fileSize={props.fileSize}
          viewUrl={downloadOnly ? null : props.viewUrl}
          imagePreviewTitle={previewImage ? props.title : undefined}
          onDownload={props.onDownload}
        />

        {hasDescription && (
          <>
            <Spacer size={2} />
            <RichContent
              content={props.description}
              className="text-md sm:text-lg"
              mentionedPersonLookup={props.mentionedPersonLookup}
              taskList={props.taskList}
              parseContent
            />
          </>
        )}

        {!props.hideReactions && (
          <>
            <Spacer size={2} />
            <Reactions {...props.reactions} />
          </>
        )}

        {!props.hideComments && (
          <>
            <Spacer size={4} />
            <div className="border-t border-stroke-base mt-8" />
            <CommentSection {...props.comments} />
          </>
        )}

        {!props.hideSubscriptions && (
          <>
            <div className="border-t border-stroke-base mt-16 mb-8" />
            <CurrentSubscriptions {...props.subscriptions} />
          </>
        )}
      </div>

      {!props.hideDeleteModal && (
        <DeleteResourceConfirmModal
          isOpen={props.deleteModal.isOpen}
          onClose={props.deleteModal.onClose}
          resourceType="file"
          resourceName={props.deleteModal.fileName}
          onConfirm={props.deleteModal.onConfirm}
        />
      )}
    </Page>
  );
}

function Title(props: FilePageNS.BaseProps) {
  return (
    <div className="mb-8 flex flex-col items-center">
      <div className="mb-6 text-content-accent text-lg md:text-2xl font-extrabold">{props.title}</div>
      <div className="flex flex-wrap justify-center gap-1 items-center text-content-accent font-medium text-sm sm:text-[16px]">
        {props.author && (
          <>
            <div className="flex items-center gap-1">
              <Avatar person={props.author} size="tiny" /> {props.author.fullName}
            </div>
            <TextSeparator />
          </>
        )}
        <FormattedTime {...props.formattedTimePreferences} time={props.postedAt} format="relative-time-or-date" />
      </div>
    </div>
  );
}

function Preview({ title, blob, isPdf }: { title: string; blob: FilePageNS.BlobPreview; isPdf: boolean }) {
  const { t } = useTranslation();
  if (blob.contentType?.includes("image")) {
    return <ImageWithPlaceholder src={blob.url} alt={title} ratio={calculateImageRatio(blob.width, blob.height)} />;
  }

  if (blob.contentType?.includes("video")) {
    const ratio = calculateImageRatio(blob.width, blob.height);

    return (
      <div
        style={{
          position: "relative",
          width: "100%",
          paddingBottom: `${ratio * 100}%`,
          overflow: "hidden",
        }}
      >
        <video controls style={{ position: "absolute", top: 0, left: 0, width: "100%", height: "100%" }}>
          <source src={blob.url} type={blob.contentType || "video/mp4"} />
          {t("Your browser does not support videos.")}
        </video>
      </div>
    );
  }

  if (isPdf) {
    return (
      <div style={{ width: "100%", height: "500px" }}>
        <iframe src={blob.url + "#toolbar=0"} width="100%" height="100%" style={{ border: "none" }} title={title} />
      </div>
    );
  }

  return null;
}

function FileInfo({
  filename,
  fileSize,
  viewUrl,
  imagePreviewTitle,
  onDownload,
}: {
  filename: string;
  fileSize: string;
  viewUrl: string | null;
  imagePreviewTitle?: string;
  onDownload: () => void;
}) {
  const { t } = useTranslation();
  const [isImagePreviewOpen, setIsImagePreviewOpen] = React.useState(false);
  const closeImagePreview = React.useCallback(() => setIsImagePreviewOpen(false), []);

  return (
    <div className="flex gap-2 justify-center items-center">
      <div className="text-content-dimmed">
        {filename} ({fileSize})
      </div>
      <div className="text-content-dimmed">•</div>
      <DimmedActionLink onClick={onDownload}>{t("Download")}</DimmedActionLink>
      {viewUrl && (
        <>
          <div className="text-content-dimmed">•</div>
          {imagePreviewTitle === undefined ? (
            <DimmedLink to={viewUrl} target="_blank">
              {t("View")}
            </DimmedLink>
          ) : (
            <>
              <DimmedActionLink onClick={() => setIsImagePreviewOpen(true)}>{t("View")}</DimmedActionLink>
              <ImagePreviewModal
                isOpen={isImagePreviewOpen}
                onClose={closeImagePreview}
                src={viewUrl}
                title={imagePreviewTitle}
                alt={imagePreviewTitle}
              />
            </>
          )}
        </>
      )}
    </div>
  );
}
