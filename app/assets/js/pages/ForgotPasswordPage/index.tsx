import * as Accounts from "@/models/accounts";
import * as React from "react";
import * as Pages from "@/components/Pages";
import * as Paper from "@/components/PaperContainer";
import { useTranslation } from "react-i18next";

import { OperatelyLogo } from "@/components/OperatelyLogo";
import { Forms, ActionLink, PrimaryButton, type FormState } from "turboui";

import { translationText } from "@/i18n";
import { PageModule } from "@/routes/types";

export default { name: "ForgotPasswordPage", loader: Pages.emptyLoader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const requestReset = Accounts.useRequestPasswordReset();

  const form = Forms.useForm({
    fields: {
      email: "",
    },
    submit: async () => {
      await requestReset.mutateAsync({ email: form.values.email.trim() });
    },
  });

  return (
    <Pages.Page title={translationText(t("Forgot Password"))} testId="forgot-password-page">
      <Paper.Root size="tiny">
        <Paper.NavigateBack to="/log_in" title={t("Back to Sign In")} />
        <Paper.Body className="h-dvh sm:h-auto">
          <div className="py-8 sm:px-4 sm:py-4">
            <OperatelyLogo width="30px" height="30px" />
            <h1 className="text-2xl font-bold mt-4">{t("Forgot Password?")}</h1>
            <p className="text-content-dimmed mb-4">{t("Get reset instructions via email.")}</p>

            {requestReset.isSuccess ? <EmailSentMessage retry={requestReset.reset} /> : <Form form={form} />}
          </div>
        </Paper.Body>
      </Paper.Root>
    </Pages.Page>
  );
}

function Form({ form }: { form: FormState<{ email: string }> }) {
  const { t } = useTranslation();

  return (
    <Forms.Form form={form}>
      <Forms.FieldGroup>
        <Forms.TextInput
          field="email"
          label={translationText(t("Email"))}
          placeholder={translationText(t("e.g. your@email.com"))}
          required
        />
      </Forms.FieldGroup>

      <PrimaryButton type="submit" testId="submit" className="w-full mt-6" loading={form.state === "submitting"}>
        {t("Send Reset Instructions")}
      </PrimaryButton>
    </Forms.Form>
  );
}

function EmailSentMessage({ retry }: { retry: () => void }) {
  const { t } = useTranslation();

  return (
    <div>
      <p className="text-content-dimmed mt-4">{t("Password reset instructions have been sent to your email.")}</p>
      <ActionLink onClick={retry}>{t("Resend Instructions")}</ActionLink>
    </div>
  );
}
