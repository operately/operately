import React from "react";
import { useTranslation } from "react-i18next";
import { GhostButton, PrimaryButton } from "../Button";
import * as Forms from "../Forms";
import type { FormState } from "../Forms/types";
import { RecoverySession, type DocumentRecovery } from "./RecoverySession";
import type { DocumentEditPage } from "./types";

type Values = DocumentEditPage.Values;

export function useRecovery(options: DocumentRecovery | undefined, original: Values) {
  const [session] = React.useState(() => options && new RecoverySession(options, original));
  const [conflict, setConflict] = React.useState(session?.conflict);
  const { t } = useTranslation();

  React.useLayoutEffect(() => {
    if (session?.waitingForRead && options && !options.readFailed) setConflict(session.reconnect(options));
  }, [session, options]);

  function prompt(form: FormState<Values>) {
    if (!conflict || !session) return null;
    const choose = (restore: boolean) => {
      const values = session.resolveConflict(restore);
      if (values) {
        form.actions.setValue("title", values.title);
        form.actions.setValue("content", values.content);
      }
      setConflict(session.conflict);
    };

    return (
      <div className="px-12 py-10" data-test-id={`recovery-conflict-${conflict.source}`}>
        <p className="mb-2 font-semibold">
          {conflict.source === "browser" ? t("Edits in this browser") : t("Private edits on the server")}
        </p>
        <p className="mb-2 break-words">{conflict.values.title}</p>
        <p className="mb-4">
          {session.hasServerAlternative
            ? t("Restoring these edits replaces your private server copy. Discarding them keeps the server copy.")
            : t(
                "This document changed after your last edit. Restoring your edits will replace the text in this editor.",
              )}
        </p>
        <div className="flex gap-3">
          <PrimaryButton testId="recovery-restore" onClick={() => choose(true)}>
            {t("Restore my edits")}
          </PrimaryButton>
          <GhostButton testId="recovery-discard" onClick={() => choose(false)}>
            {t("Discard my edits")}
          </GhostButton>
        </div>
      </div>
    );
  }

  return { session, fields: session?.initial ?? original, prompt };
}

export function RecoveryStatus({ session }: { session: RecoverySession }) {
  const { t } = useTranslation();
  const form = Forms.useFormContext<Values>();
  const status = React.useSyncExternalStore(session.subscribe, session.getStatus);

  React.useLayoutEffect(() => {
    session.update(form.values);
  }, [form.values, session]);

  React.useEffect(() => {
    if (status !== "failed" && status !== "local" && status !== "saving") return;
    const warn = (event: BeforeUnloadEvent) => {
      event.preventDefault();
      event.returnValue = true;
    };
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [status]);

  if (status === "failed") {
    return <Forms.ErrorMessage error={t("Autosave unavailable. Copy your work before leaving this page.")} />;
  }

  const messages = {
    idle: t("Your edits will be autosaved privately."),
    restored: t("Your unsaved edits were restored."),
    saving: t("Saving a private copy…"),
    saved: t("Private copy saved."),
    local: t("Saved in this browser only. Retrying…"),
  };

  return (
    <p className="mb-3 text-sm text-content-dimmed" role="status" data-test-id={`recovery-${status}`}>
      {messages[status]}
    </p>
  );
}
