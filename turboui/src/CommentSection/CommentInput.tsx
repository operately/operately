import type { JSONContent } from "@tiptap/core";
import i18n, { tn } from "../i18n";
import { useTranslation } from "react-i18next";
import React, { useState } from "react";
import { Avatar, AvatarList } from "../Avatar";
import type { AvatarPerson } from "../Avatar";
import { shortName } from "../Avatar/AvatarWithName";
import { PrimaryButton, SecondaryButton } from "../Button";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { CommentInputProps, CommentNotificationInfo, Person } from "./types";
import { IconPaperclip } from "../icons";
import { useAddFile } from "../ResourceHub/useAddFile";
import { AddBlobsEditorCommand } from "../RichEditor/Blob/AddBlobsEditorCommand";
import { Editor, useEditor } from "../RichEditor";
import { showErrorToast } from "../Toasts";
import { useDraftActivatedInput } from "./useDraftActivatedInput";

interface CommentInputActiveProps extends CommentInputProps {
  currentUser: Person;
  onBlur: () => void;
  onPost: (content: JSONContent) => Promise<boolean | void>;
  restoredContent?: JSONContent;
  initialFiles?: File[];
  scrollOnOpen: boolean;
}

interface CommentInputInactiveProps {
  currentUser: Person;
  compact?: boolean;
  canAttach: boolean;
  onStart: (files?: File[]) => void;
}

export function CommentInput({
  form,
  currentUser,
  richTextHandlers,
  notificationInfo,
  initiallyActive,
  compact,
  hideToolbar,
  waitForSuccess,
  submitDisabled,
  onCancel,
}: CommentInputProps & { currentUser: Person }) {
  const { t } = useTranslation();
  const { active, activate, deactivate } = useDraftActivatedInput(form.commentDraftKey);
  const composerVersion = React.useRef(0);
  const [restoredContent, setRestoredContent] = useState<JSONContent>();
  const [initialFiles, setInitialFiles] = useState<File[]>();
  const [scrollOnOpen, setScrollOnOpen] = useState(false);
  const mounted = React.useRef(true);

  React.useEffect(() => {
    if (initiallyActive) activate();
  }, [initiallyActive, activate]);

  React.useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  const startComment = () => {
    composerVersion.current += 1;
    activate();
  };

  const closeInput = () => {
    setRestoredContent(undefined);
    setInitialFiles(undefined);
    setScrollOnOpen(false);
    deactivate();
  };

  const postComment = async (content: JSONContent) => {
    if (waitForSuccess) {
      try {
        return (await form.postComment(content)) !== false;
      } catch {
        showErrorToast(t("Comment not posted"), t("Your draft has been kept for retry."));
        return false;
      }
    }
    const submittedVersion = composerVersion.current;
    // Close before the host adds its optimistic row; keep recovery outside the unmounted editor.
    closeInput();
    try {
      if ((await form.postComment(content)) !== false) return true;
    } catch {
      // Handle false results and rejected requests the same way below.
    }

    if (!mounted.current) return false;

    // Starting another comment discards recovery of this one, even if the newer comment was cancelled.
    if (composerVersion.current !== submittedVersion) {
      showErrorToast(t("Comment not posted"), t("Please try again."));
      return false;
    }

    setRestoredContent(content);
    startComment();
    showErrorToast(t("Comment not posted"), t("Your draft has been kept for retry."));
    return false;
  };

  if (active) {
    return (
      <CommentInputActive
        key={composerVersion.current}
        form={form}
        currentUser={currentUser}
        onBlur={closeInput}
        onPost={postComment}
        restoredContent={restoredContent}
        initialFiles={initialFiles}
        scrollOnOpen={scrollOnOpen}
        richTextHandlers={richTextHandlers}
        notificationInfo={notificationInfo}
        compact={compact}
        hideToolbar={hideToolbar}
        waitForSuccess={waitForSuccess}
        submitDisabled={submitDisabled}
        onCancel={onCancel}
      />
    );
  }

  return (
    <CommentInputInactive
      currentUser={currentUser}
      compact={compact}
      canAttach={!!richTextHandlers.uploadFile && !hideToolbar}
      onStart={(files) => {
        setInitialFiles(files);
        setScrollOnOpen(true);
        startComment();
      }}
    />
  );
}

function CommentInputInactive({ currentUser, compact, canAttach, onStart }: CommentInputInactiveProps) {
  const { t } = useTranslation();
  const { files, selectFiles } = useAddFile();

  React.useEffect(() => {
    if (files?.length) onStart(files);
  }, [files, onStart]);

  return (
    <div className={`flex items-center gap-3 ${compact ? "mt-2" : "py-4 sm:py-6"}`}>
      <Avatar person={currentUser} size={compact ? "small" : "normal"} />
      <div className="flex min-w-0 flex-1 items-stretch rounded-lg border border-surface-outline bg-surface-base text-sm text-content-dimmed hover:border-content-subtle focus-within:border-content-dimmed">
        <UnstyledButton
          className={`min-w-0 flex-1 cursor-text rounded-lg px-3.5 text-left ${compact ? "min-h-9" : "min-h-[46px]"}`}
          testId="add-comment"
          onClick={() => onStart()}
        >
          {t("Write a comment…")}
        </UnstyledButton>
        {canAttach && (
          <UnstyledButton
            ariaLabel={t("Add an Image or File")}
            className="flex w-11 shrink-0 cursor-pointer items-center justify-center rounded-lg hover:text-content-accent"
            testId="attach-comment-file"
            onClick={selectFiles}
          >
            <IconPaperclip size={17} aria-hidden />
          </UnstyledButton>
        )}
      </div>
    </div>
  );
}

function CommentInputActive({
  compact,
  hideToolbar,
  form,
  currentUser,
  onBlur,
  onPost,
  restoredContent,
  initialFiles,
  scrollOnOpen,
  richTextHandlers,
  notificationInfo,
  waitForSuccess,
  submitDisabled,
  onCancel,
}: CommentInputActiveProps) {
  const { t } = useTranslation();
  const composerRef = React.useRef<HTMLDivElement>(null);
  const filesOnMount = React.useRef(initialFiles);
  const restoreOnMount = React.useRef(restoredContent);
  const posting = React.useRef(false);
  const [pending, setPending] = useState(false);

  const editor = useEditor({
    content: "",
    editable: true,
    placeholder: t("Write a comment…"),
    handlers: richTextHandlers,
    autoFocus: true,
    className: `${compact ? "min-h-[100px]" : "min-h-[200px]"} px-4 py-3`,
    localDraft: { key: form.commentDraftKey },
  });

  const { uploading } = editor;

  React.useEffect(() => {
    const files = filesOnMount.current;
    const { uploadFile } = richTextHandlers;
    if (!files || !editor.editor || !uploadFile) return;
    filesOnMount.current = undefined;

    AddBlobsEditorCommand({
      files,
      pos: editor.editor.state.selection.from,
      view: editor.editor.view,
      uploadFile,
      continueInParagraph: true,
    });
  }, [editor.editor, richTextHandlers.uploadFile]);

  React.useLayoutEffect(() => {
    if (scrollOnOpen && editor.editor) {
      // Autofocus reveals the caret, which can leave the rest of the composer below the viewport.
      composerRef.current?.scrollIntoView?.({ block: "nearest", inline: "nearest" });
    }
  }, [scrollOnOpen, editor.editor]);

  React.useEffect(() => {
    if (!editor.editor || !restoreOnMount.current) return;
    // Emit an update so the restored content is also saved by the normal local-draft handler.
    editor.editor.commands.setContent(restoreOnMount.current, { emitUpdate: true });
    restoreOnMount.current = undefined;
  }, [editor.editor]);

  const handlePost = async () => {
    const content = editor.getJson();
    if (!content || editor.empty || uploading || form.submitting || submitDisabled || posting.current) return;

    if (waitForSuccess) {
      posting.current = true;
      editor.editor?.setEditable(false, false);
      setPending(true);
      try {
        if ((await onPost(content)) !== false) {
          editor.clearLocalDraft();
          onBlur();
        }
      } finally {
        posting.current = false;
        if (editor.editor && !editor.editor.isDestroyed) editor.editor.setEditable(true, false);
        setPending(false);
      }
      return;
    }

    editor.clearLocalDraft();
    void onPost(content);
  };

  const handleCancel = () => {
    if (posting.current) return;
    editor.clearLocalDraft();
    onBlur();
    onCancel?.();
  };

  React.useEffect(() => {
    const handleEscapeKey = (e: KeyboardEvent) => {
      if (!waitForSuccess && e.key === "Escape" && !e.defaultPrevented) {
        handleCancel();
      }
    };

    document.addEventListener("keydown", handleEscapeKey);
    return () => {
      document.removeEventListener("keydown", handleEscapeKey);
    };
  }, [handleCancel]);

  return (
    <div
      ref={composerRef}
      className="py-6 flex items-start gap-3"
      data-test-id="new-comment-form"
      data-has-comment-draft={!editor.empty || undefined}
      aria-busy={pending}
    >
      <Avatar person={currentUser} size="normal" />
      <div className="flex-1 min-w-0">
        <div className="border border-surface-outline rounded-lg overflow-hidden">
          <Editor editor={editor} hideBorder hideToolbar={hideToolbar} padding="p-0" />

          <div className="flex justify-between items-center m-4">
            <div className="flex items-center gap-2">
              <PrimaryButton
                size="xs"
                onClick={handlePost}
                loading={form.submitting || uploading || pending}
                disabled={editor.empty || uploading || submitDisabled || pending}
                testId="post-comment"
              >
                {uploading ? t("Uploading...") : t("Post")}
              </PrimaryButton>

              <SecondaryButton size="xs" onClick={handleCancel} disabled={pending}>
                {t("Cancel")}
              </SecondaryButton>
            </div>
          </div>

          {notificationInfo && <CommentNotificationSummary info={notificationInfo} />}
        </div>
      </div>
    </div>
  );
}

function CommentNotificationSummary({ info }: { info: CommentNotificationInfo }) {
  const { t } = useTranslation();
  const subscribedPeople = (info.subscribedPeople ?? []).filter((person) => person.id !== info.currentUserId);
  const [showAllRecipients, setShowAllRecipients] = useState(false);
  const recipientSummary = buildRecipientSummary(subscribedPeople, info.entityLabel);

  return (
    <div className="border-t border-surface-outline px-4 py-3 bg-surface-dimmed/40">
      <div className="flex items-center gap-3">
        <AvatarList people={subscribedPeople} size="tiny" stacked maxElements={6} wrap={false} />
        <div className="min-w-0">
          <div className="text-xs text-content-base flex flex-wrap items-center gap-x-1 gap-y-1">
            <span>{recipientSummary.message}</span>
            {recipientSummary.hasHiddenRecipients && (
              <button
                type="button"
                className="text-content-link hover:underline"
                onClick={() => setShowAllRecipients((prev) => !prev)}
              >
                {showAllRecipients ? t("Hide list") : t("View all")}
              </button>
            )}
          </div>
          {showAllRecipients && recipientSummary.allNames.length > 0 && (
            <div className="text-xs text-content-dimmed mt-1">{recipientSummary.allNames.join(", ")}</div>
          )}
          {!info.isCurrentUserSubscribed && subscribedPeople.length > 0 && (
            <div className="text-xs text-content-dimmed mt-1">{t("Tip: Subscribe if you want notifications too.")}</div>
          )}
        </div>
      </div>
    </div>
  );
}

function buildRecipientSummary(people: AvatarPerson[], entityLabel: "task" | "milestone") {
  const names = people
    .map((person) => (person.fullName ? shortName(person.fullName) : null))
    .filter(Boolean) as string[];

  if (names.length === 0) {
    return {
      message:
        entityLabel === "task"
          ? i18n.t("Tip: @-mention someone to notify them about this task.")
          : i18n.t("Tip: @-mention someone to notify them about this milestone."),
      allNames: [],
      hasHiddenRecipients: false,
    };
  }

  if (names.length === 1) {
    return {
      message: withSentencePeriod(i18n.t("This comment will notify {{name}}", { name: names[0] })),
      allNames: names,
      hasHiddenRecipients: false,
    };
  }

  if (names.length === 2) {
    return {
      message: withSentencePeriod(
        i18n.t("This comment will notify {{first}} and {{second}}", {
          first: names[0],
          second: names[1],
        }),
      ),
      allNames: names,
      hasHiddenRecipients: false,
    };
  }

  const remainingCount = names.length - 2;
  return {
    message: tn(
      "This comment will notify {{first}}, {{second}}, and 1 other.",
      "This comment will notify {{first}}, {{second}}, and {{count}} others.",
      remainingCount,
      { first: names[0], second: names[1] },
    ),
    allNames: names,
    hasHiddenRecipients: true,
  };
}

function withSentencePeriod(message: string) {
  return message.endsWith(".") ? message : `${message}.`;
}
