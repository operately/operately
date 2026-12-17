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

  function prompt(form: FormState<Values>) {
    if (!conflict || !session) return null;
    const choose = (values: Values | null) => {
      if (values) {
        form.actions.setValue("title", values.title);
        form.actions.setValue("content", values.content);
      }
      setConflict(null);
    };

    return (
      <div className="px-12 py-10">
        <p className="mb-4">
          {t("This document changed after your last edit. Restoring your edits will replace the text in this editor.")}
        </p>
        <div className="flex gap-3">
          <PrimaryButton onClick={() => choose(conflict)}>{t("Restore my edits")}</PrimaryButton>
          <GhostButton
            onClick={() => {
              choose(session.dismissConflict());
            }}
          >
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
    if (form.state !== "uploading") session.update(form.values);
  }, [form.state, form.values, session]);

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
