import * as React from "react";
import { useTranslation } from "react-i18next";

import * as Billing from "@/models/billing";
import * as Companies from "@/models/companies";
import * as Permissions from "@/models/permissions";

import { PageModule } from "@/routes/types";
import { includesId, usePaths } from "@/routes/paths";
import { useNavigate, useSearchParams } from "react-router";
import { CompanyAdminAddPeoplePage, InviteMemberForm, showErrorToast } from "turboui";
import i18n, { translationText } from "@/i18n";
import { validateEmail } from "@/features/auth/validateEmail";

import { loader, useLoadedData } from "./loader";
import { useMe } from "@/contexts/CurrentCompanyContext";
export default { name: "CompanyAdminAddPeoplePage", loader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const { company, ownerIds, deliveryMode, retryDelivery, retryingDelivery } = useLoadedData();
  const navigate = useNavigate();
  const paths = usePaths();
  const me = useMe();
  const [searchParams] = useSearchParams();

  const [state, setState] = React.useState<CompanyAdminAddPeoplePage.PageState>({ state: "form" });
  const [limitGuidance, setLimitGuidance] = React.useState<Billing.BillingLimitGuidance | null>(null);
  const [values, setValues] = React.useState<InviteMemberForm.Values>({ fullName: "", email: "", title: "" });
  const [errors, setErrors] = React.useState<InviteMemberForm.Errors>({});
  const memberTypeParam = searchParams.get("memberType");
  const memberType: CompanyAdminAddPeoplePage.MemberType =
    memberTypeParam === "outside_collaborator" ? "outside_collaborator" : "team_member";
  const viewerRole: Billing.BillingLimitViewerRole = includesId(ownerIds, me?.id) ? "owner" : "company_admin";

  const { mutateAsync: grantAccess, isPending: isGrantingAccess } = Permissions.useGrantResourceAccess();

  const navigationItems = React.useMemo(
    () => [
      { to: paths.companyAdminPath(), label: t("Company Administration") },
      { to: paths.companyManagePeoplePath(), label: t("Manage Team Members") },
    ],
    [paths, t],
  );

  const handleFormChange = React.useCallback((field: InviteMemberForm.Field, value: string) => {
    setValues((prev) => ({ ...prev, [field]: value }));
  }, []);

  const resetForm = React.useCallback(() => {
    setValues({ fullName: "", email: "", title: "" });
    setErrors({});
  }, []);

  const handleInviteAnother = React.useCallback(() => {
    setState({ state: "form" });
    setLimitGuidance(null);
    resetForm();
  }, [resetForm]);

  const handleCancel = React.useCallback(() => {
    navigate(paths.companyManagePeoplePath());
  }, [navigate, paths]);

  const handleGoBack = React.useCallback(() => {
    navigate(-1);
  }, [navigate]);

  const { handleSubmit, isSubmitting, spaces, goals, projects } = useInviteSubmit(
    memberType,
    viewerRole,
    paths,
    values,
    setErrors,
    setLimitGuidance,
    setState,
  );

  const commonProps = {
    companyName: company.name || "",
    navigationItems,
    state,
    formValues: values,
    formErrors: errors,
    onFormChange: handleFormChange,
    deliveryMode,
    onSubmit: deliveryMode === "unavailable" ? retryDelivery : handleSubmit,
    onCancel: handleCancel,
    onInviteAnother: handleInviteAnother,
    onGoBack: handleGoBack,
    goBackLabel: t("Back"),
    isSubmitting: isSubmitting || retryingDelivery || deliveryMode === "loading",
    memberType,
    spaces,
    goals,
    projects,
    onGrantAccess: grantAccess,
    isGrantingAccess,
  };

  if (limitGuidance) {
    return (
      <CompanyAdminAddPeoplePage
        {...commonProps}
        limitGuidance={limitGuidance}
        onCloseLimitGuidance={() => setLimitGuidance(null)}
      />
    );
  }

  return <CompanyAdminAddPeoplePage {...commonProps} />;
}

function useInviteSubmit(
  memberType: CompanyAdminAddPeoplePage.MemberType,
  viewerRole: Billing.BillingLimitViewerRole,
  paths: ReturnType<typeof usePaths>,
  values: InviteMemberForm.Values,
  setErrors: React.Dispatch<React.SetStateAction<InviteMemberForm.Errors>>,
  setLimitGuidance: React.Dispatch<React.SetStateAction<Billing.BillingLimitGuidance | null>>,
  setState: React.Dispatch<React.SetStateAction<CompanyAdminAddPeoplePage.PageState>>,
) {
  const loadCollaboratorResources = Companies.useLoadCollaboratorResources();
  const { mutateAsync: add } = Companies.useAddCompanyMember();
  const { mutateAsync: inviteGuest } = Companies.useInviteGuest();

  const [spaces, setSpaces] = React.useState<CompanyAdminAddPeoplePage.ResourceOption[]>([]);
  const [goals, setGoals] = React.useState<CompanyAdminAddPeoplePage.ResourceOption[]>([]);
  const [projects, setProjects] = React.useState<CompanyAdminAddPeoplePage.ResourceOption[]>([]);
  const [isSubmitting, setIsSubmitting] = React.useState(false);

  const handleSubmit = React.useCallback(async () => {
    if (isSubmitting) return;

    const validationErrors = validateInvite(values);
    if (Object.keys(validationErrors).length > 0) {
      setErrors(validationErrors);
      return;
    }

    setErrors({});
    setLimitGuidance(null);
    setIsSubmitting(true);

    try {
      const payload = {
        fullName: values.fullName.trim(),
        email: values.email.trim(),
        title: values.title.trim(),
      };
      const res = memberType === "outside_collaborator" ? await inviteGuest(payload) : await add(payload);

      const personId = res.personId || "";

      if (memberType === "outside_collaborator") {
        const resources = await loadCollaboratorResources();
        setSpaces(resources.spaces);
        setGoals(resources.goals);
        setProjects(resources.projects);
      }

      const token = res.inviteLink?.token;
      const inviteLink = token ? Companies.createInvitationUrl(token) : null;
      setState({ state: "invited", inviteLink, fullName: values.fullName, personId });

      setErrors({});
    } catch (e) {
      console.error(e);
      const limitError = Billing.extractLimitError(e);

      if (limitError?.code === "member_count_limit_exceeded") {
        setLimitGuidance(
          Billing.buildMemberLimitGuidance(limitError, viewerRole, {
            companyBillingPath: () => paths.companyBillingPath(),
            companyBillingPlansPath: (opts) => paths.companyBillingPlansPath(opts),
          }),
        );
        return;
      }

      const serverError = extractServerError(e);
      if (serverError) {
        const { field, message } = serverError;
        const nextErrors: InviteMemberForm.Errors = {};

        if (field === "email") nextErrors.email = message;
        if (field === "full_name") nextErrors.fullName = message;

        if (Object.keys(nextErrors).length > 0) {
          setErrors(nextErrors);
        } else {
          showErrorToast(
            memberType === "outside_collaborator"
              ? i18n.t("Unable to invite collaborator")
              : i18n.t("Unable to add team member"),
            message,
          );
        }
      }
    } finally {
      setIsSubmitting(false);
    }
  }, [
    add,
    inviteGuest,
    isSubmitting,
    memberType,
    paths,
    loadCollaboratorResources,
    setErrors,
    setLimitGuidance,
    setState,
    setSpaces,
    setGoals,
    setProjects,
    values,
    viewerRole,
  ]);

  return { spaces, goals, projects, handleSubmit, isSubmitting };
}
function validateInvite(values: InviteMemberForm.Values): InviteMemberForm.Errors {
  const errors: InviteMemberForm.Errors = {};
  const name = values.fullName.trim();
  const email = values.email.trim();

  if (!name) {
    errors.fullName = translationText(i18n.t("Name is required"));
  } else if (name.length < 3) {
    errors.fullName = translationText(i18n.t("Must be at least {{minLength}} characters long", { minLength: 3 }));
  } else if (Array.from(name).length > 255) {
    errors.fullName = translationText(i18n.t("Must be at most {{maxLength}} characters long", { maxLength: 255 }));
  }

  if (!email) {
    errors.email = translationText(i18n.t("Email is required"));
  } else if (!validateEmail(email)) {
    errors.email = translationText(i18n.t("Enter a valid email address"));
  }

  return errors;
}

function extractServerError(error: unknown): { message: string; field: unknown } | null {
  if (!error || typeof error !== "object" || !("response" in error)) return null;
  const response = error.response;
  if (!response || typeof response !== "object" || !("data" in response)) return null;
  const data = response.data;
  if (!data || typeof data !== "object" || !("message" in data) || typeof data.message !== "string") return null;
  const details = "details" in data ? data.details : null;
  const field = details && typeof details === "object" && "field" in details ? details.field : null;
  return { message: data.message, field };
}
