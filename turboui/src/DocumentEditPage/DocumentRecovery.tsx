import React from "react";
import { useTranslation } from "react-i18next";
import { PrimaryButton, SecondaryButton } from "../Button";
import * as Forms from "../Forms";
import type { FormState } from "../Forms/types";
import { Modal } from "../Modal";
import { dismissToast, showErrorToast, showSuccessToast } from "../Toasts";
import { RecoverySession, type DocumentRecovery } from "./RecoverySession";
import type { DocumentEditPage } from "./types";

type Values = DocumentEditPage.Values;

export function useRecovery(options: DocumentRecovery | undefined, original: Values) {
  const [session] = React.useState<RecoverySession | undefined>(
    () => options && new RecoverySession(options, original, (next) => setConflict(next)),
  );
  const [conflict, setConflict] = React.useState(session?.conflict);
  useWarnBeforeLeaving(!!conflict && session?.getStatus() === "failed");
  const { t } = useTranslation();

  React.useLayoutEffect(() => {
    if (session?.waitingForRead && options && !options.readFailed) session.reconnect(options);
  }, [session, options]);

  function prompt(form: FormState<Values>) {
    if (!conflict || !session) return null;
    const { otherCopy, source } = conflict;
    const title = conflict.values.title.trim() || t("Untitled");

    function getPromptLabels() {
      if (otherCopy) {
        return {
          heading: t("Which edits do you want to keep?"),
          message: t("Another tab or browser autosaved a different version of “{{title}}”. You can only keep one.", {
            title,
          }),
          keep: t("Keep current edits"),
          discard: t("Use autosaved edits"),
        };
      }

      if (otherCopy === null) {
        return {
          heading: t("Keep your edits?"),
          message: t("The autosaved version of “{{title}}” is no longer available.", { title }),
          keep: t("Keep current edits"),
          discard: t("Discard my edits"),
        };
      }

      return {
        heading: t("Restore your edits?"),
        message: t("“{{title}}” has changed since your last edit. You can review your edits before saving.", { title }),
        keep: t("Restore my edits"),
        discard: t("Discard my edits"),
      };
    }

    const labels = getPromptLabels();
    const choose = (restore: boolean) => {
      const values = session.resolveConflict(restore);
      if (values) {
        form.actions.setValue("title", values.title);
        form.actions.setValue("content", values.content);
      }
      setConflict(session.conflict);
    };

    return (
      <Modal
        isOpen
        onClose={null}
        trapFocus
        size="medium"
        title={labels.heading}
        testId={`recovery-conflict-${source}`}
      >
        {/* Focus the message so typing Space or Enter when the modal opens cannot discard edits. */}
        <p tabIndex={0} className="break-words text-content-base outline-none">
          {labels.message}
        </p>
        <div className="mt-6 flex flex-col gap-3 sm:flex-row sm:flex-wrap">
          <PrimaryButton
            testId="recovery-restore"
            className="max-w-full !whitespace-normal"
            onClick={() => choose(true)}
          >
            {labels.keep}
          </PrimaryButton>
          <SecondaryButton
            testId="recovery-discard"
            className="max-w-full !whitespace-normal"
            onClick={() => choose(false)}
          >
            {labels.discard}
          </SecondaryButton>
        </div>
      </Modal>
    );
  }

  return { session, fields: session?.initial ?? original, prompt };
}

export function DocumentAutosave({ session }: { session: RecoverySession }) {
  const { t } = useTranslation();
  const form = Forms.useFormContext<Values>();
  const status = React.useSyncExternalStore(session.subscribe, session.getStatus);

  React.useLayoutEffect(() => {
    session.update(form.values, form.state === "uploading");
  }, [form.values, form.state, session]);

  useWarnBeforeLeaving(status === "failed" || status === "local" || status === "saving");

  const toastId = React.useId();
  const lastNotice = React.useRef<typeof status>("idle");

  React.useEffect(() => {
    // Typing during an outage can switch repeatedly between saving and local.
    if (status === "saving" || status === lastNotice.current) return;

    const previous = lastNotice.current;
    lastNotice.current = status;
    if (status === "restored") {
      showSuccessToast(t("Your unsaved edits were restored."), "", { id: toastId });
    } else if (status === "local") {
      showErrorToast(t("Saved in this browser only. Retrying…"), "", { id: toastId });
    } else if (status === "failed") {
      showErrorToast(t("Autosave unavailable. Copy your work before leaving this page."), "", { id: toastId });
    } else if (previous === "local" || previous === "failed") {
      dismissToast(toastId);
    }
  }, [status, t, toastId]);

  return null;
}

function useWarnBeforeLeaving(enabled: boolean) {
  React.useEffect(() => {
    if (!enabled) return;
    const warn = (event: BeforeUnloadEvent) => {
      event.preventDefault();
      event.returnValue = true;
    };
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [enabled]);
}
