import { loader, useLoadedData } from "./loader";

import * as Pages from "@/components/Pages";
import * as Paper from "@/components/PaperContainer";
import * as Invitations from "@/models/invitations";
import { PageModule } from "@/routes/types";
import * as React from "react";
import { Trans, useTranslation } from "react-i18next";

import { OperatelyLogo } from "@/components/OperatelyLogo";
import { SignInWithGoogleButton } from "@/features/auth/Buttons";
import { translationText } from "@/i18n";
import { useLogInAfterSignup } from "@/features/auth/useLogInAfterSignup";

import { logOut } from "@/routes/auth";
import csrfToken from "@/utils/csrf_token";
import { PasswordStrength } from "@/features/auth/PasswordStrength";
import { validatePassword } from "@/features/auth/validatePassword";
import { Forms, PrimaryButton } from "turboui";

export default { name: "JoinPage", loader, Page } as PageModule;

type LoadedData = Exclude<ReturnType<typeof useLoadedData>, null | "invalid">;

function Page() {
  const { t } = useTranslation();
  const data = useLoadedData();
  if (!data) return null;
  if (data === "invalid") {
    return (
      <Paper.Root size="small">
        <Paper.Body>
          {t("This invitation is no longer valid. Ask your company administrator for a new link.")}
        </Paper.Body>
      </Paper.Root>
    );
  }

  const retry = new URLSearchParams(window.location.search).get("retry") === "1";

  return (
    <Pages.Page title={translationText(t("Welcome to Operately!"))}>
      <Paper.Root size="small">
        <div className="mt-24"></div>

        <Paper.Body>
          <Header inviteLink={data.inviteLink} member={data.member} />
          {retry && (
            <div role="alert" className="mb-4 text-sm text-content-error">
              {t("Something went wrong while joining. Please try again.")}
            </div>
          )}
          <InvitationAction {...data} />
        </Paper.Body>
        <WhatHappensNext inviteLink={data.inviteLink} />
      </Paper.Root>
    </Pages.Page>
  );
}

function Header({ inviteLink, member }: Pick<LoadedData, "inviteLink" | "member">) {
  const { t } = useTranslation();

  return (
    <div className="flex items-center justify-between mb-10">
      <div className="">
        <div className="text-content-accent text-2xl font-extrabold">{t("Welcome to Operately!")}</div>
        <div className="text-content-accent mt-1">
          <Trans
            i18nKey="You were invited by {{author}} to join {{company}}."
            values={{ author: inviteLink.author?.fullName, company: inviteLink.company?.name }}
          />
        </div>
        <div className="text-content-dimmed text-sm mt-2">
          <Trans
            i18nKey="You are joining as <name>{{name}}</name>"
            values={{ name: member.fullName }}
            components={{ name: <span className="font-semibold" /> }}
          />
          <span className="mx-1">&middot;</span>
          <span className="break-all">{member.email}</span>
        </div>
      </div>
      <OperatelyLogo width="40" height="40" />
    </div>
  );
}

function WhatHappensNext({ inviteLink }: Pick<LoadedData, "inviteLink">) {
  return (
    <div className="my-8 text-center px-20">
      <Trans
        i18nKey="<bold>What happens next?</bold> You will join the {{company}} company."
        values={{ company: inviteLink.company?.name }}
        components={{ bold: <span className="font-bold" /> }}
      />
    </div>
  );
}

function InvitationAction(data: LoadedData) {
  const { t } = useTranslation();

  switch (data.action) {
    case "join":
      return (
        <form action="/accounts/join" method="post">
          <input type="hidden" name="_csrf_token" value={csrfToken() ?? ""} />
          <input type="hidden" name="token" value={data.token} />
          <PrimaryButton type="submit" testId="join-company" className="w-full" size="base">
            {t("Join Company")}
          </PrimaryButton>
        </form>
      );
    case "switch_account":
      return (
        <PrimaryButton
          className="w-full"
          size="base"
          testId="switch-account"
          onClick={async () => {
            if ((await logOut()) === "success") window.location.reload();
          }}
        >
          {t("Switch account")}
        </PrimaryButton>
      );
    case "sign_in":
      return (
        <PrimaryButton
          className="w-full"
          size="base"
          testId="sign-in"
          linkTo={`/log_in?redirect_to=${encodeURIComponent("/join?token=" + data.token)}`}
        >
          {t("Sign in")}
        </PrimaryButton>
      );
    default:
      return <Form {...data} />;
  }
}

function Form({ inviteLink, token, member, action }: LoadedData) {
  const { t } = useTranslation();
  const { mutateAsync: join } = Invitations.useJoinCompany();
  const logInAfterSignup = useLogInAfterSignup();

  const form = Forms.useForm({
    fields: {
      password: "",
      passwordConfirmation: "",
    },
    validate: (addError) => {
      if (action && !validatePassword(form.values.password.trim()).isValid) {
        addError(
          "password",
          t(
            "Password must be at least 12 characters and include a number, a lowercase letter, and an uppercase letter",
          ),
        );
      }
      if (form.values.password !== form.values.passwordConfirmation) {
        addError("passwordConfirmation", t("Passwords do not match"));
      }
    },
    submit: async () => {
      await join({
        token: token,
        password: form.values.password.trim(),
        passwordConfirmation: form.values.passwordConfirmation.trim(),
      });

      const redirectTo = inviteLink.company ? `/${inviteLink.company.id}` : "/";
      await logInAfterSignup(member.email, form.values.password.trim(), redirectTo);
    },
  });

  return (
    <Forms.Form form={form}>
      {window.appConfig.allowLoginWithEmail && (
        <>
          <Forms.FieldGroup>
            <Forms.PasswordInput
              label={t("Choose a password (minimum 12 characters)")}
              field={"password"}
              minLength={12}
              maxLength={72}
            />
            {action && <PasswordStrength password={form.values.password} />}
            <Forms.PasswordInput
              label={t("Repeat password")}
              field={"passwordConfirmation"}
              minLength={12}
              maxLength={72}
            />
          </Forms.FieldGroup>

          <Forms.Submit
            saveText={translationText(action ? t("Join Company") : t("Set password & Log in"))}
            buttonSize="base"
            className="w-full"
          />
        </>
      )}

      {window.appConfig.allowLoginWithGoogle && <GoogleLogin member={member} token={token} />}
    </Forms.Form>
  );
}

function GoogleLogin({ member, token }: Pick<LoadedData, "member" | "token">) {
  return (
    <div>
      {window.appConfig.allowLoginWithEmail && <OrSeparator />}
      <div className="space-y-2">
        <SignInWithGoogleButton inviteToken={token} />
        <div className="text-xs text-content-dimmed">
          <Trans
            i18nKey="* If you sign in with Google, you must use <email>{{email}}</email>."
            values={{ email: member.email }}
            components={{ email: <span className="font-semibold break-all" /> }}
          />
        </div>
      </div>
    </div>
  );
}

function OrSeparator() {
  const { t } = useTranslation();

  return (
    <div className="flex items-center gap-4 my-6 text-content-dimmed uppercase text-xs font-medium tracking-wide">
      <div className="border-t border-stroke-base flex-1" />
      {t("or")}
      <div className="border-t border-stroke-base flex-1" />
    </div>
  );
}
