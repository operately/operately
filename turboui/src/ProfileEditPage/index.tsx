import React from "react";
import { useTranslation } from "react-i18next";
import { Page } from "../Page";
import { Avatar } from "../Avatar";
import { SecondaryButton, PrimaryButton } from "../Button";
import { Menu, MenuActionItem } from "../Menu";
import { Textfield } from "../FormElements/Textfield";
import { DimmedLink } from "../Link";
import { PersonField } from "../PersonField";
import { createTestId } from "../TestableElement";
import { IconCamera, IconChevronRight } from "../icons";
import { translationText } from "../i18n";
import { Editor, useEditor } from "../RichEditor";
import { RichEditorHandlers } from "../RichEditor/useEditor";
import type { ProfilePolicyRequirement } from "../ApiTypes";

export namespace ProfileEditPage {
  export interface Person {
    id: string;
    fullName: string;
    avatarUrl: string | null;
    title?: string;
    profileLink?: string;
  }

  export interface Props {
    // Person data
    person: Person;

    // Form fields
    fullName: string;
    title: string;
    aboutMe: any;
    contactDetails?: React.ReactNode;
    manager: Person | null;

    // Form handlers
    onFullNameChange: (value: string) => void;
    onTitleChange: (value: string) => void;
    onAboutMeChange: (value: any) => void;
    onManagerChange: (person: Person | null) => void;
    onSubmit: () => Promise<void>;
    onCancel?: () => void;

    // Avatar management
    onAvatarUpload?: (file: File) => Promise<void>;
    onAvatarRemove?: () => Promise<void>;
    avatarUploading?: boolean;
    avatarUploadProgress?: number | null;
    avatarError?: string | null;
    canChangeAvatar?: boolean;
    missingProfileRequirements?: ProfilePolicyRequirement[];

    // Manager search
    managerSearch: PersonField.SearchData;

    // Rich text handlers
    richTextHandlers: RichEditorHandlers;
    localDraftKeyBase?: string;

    // Options
    isCurrentUser: boolean;

    // Navigation paths
    fromLocation: string | null;
    companyAdminPath: string;
    managePeoplePath: string;
    homePath: string;

    // State
    isSubmitting?: boolean;
  }
}

export function ProfileEditPage(props: ProfileEditPage.Props) {
  const { t } = useTranslation();
  const formId = React.useId();
  const managerLabel = props.isCurrentUser ? t("Who is your manager?") : t("Who is their manager?");

  const navigation =
    props.fromLocation === "admin-manage-people"
      ? [
          { label: t("Company Administration"), to: props.companyAdminPath },
          { label: t("Manage Team Members"), to: props.managePeoplePath },
        ]
      : [{ label: t("Home"), to: props.homePath }];

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    await props.onSubmit();
  };

  return (
    <Page title={translationText(t("Edit Profile"))} size="small" testId="profile-edit-page">
      <div className="p-5 sm:p-8">
        <header className="mb-6">
          <nav
            aria-label={t("Breadcrumb")}
            className="mb-1 flex flex-wrap items-center gap-1.5"
            data-test-id="navigation"
          >
            {navigation.map((item, index) => (
              <React.Fragment key={item.to}>
                {index > 0 && <IconChevronRight size={12} className="shrink-0 text-content-dimmed" aria-hidden />}
                <DimmedLink
                  to={item.to}
                  underline="hover"
                  className="text-sm"
                  testId={createTestId("nav-item", item.label)}
                >
                  {item.label}
                </DimmedLink>
              </React.Fragment>
            ))}
          </nav>
          <h1 className="text-2xl font-semibold tracking-tight">{t("Edit Profile")}</h1>
        </header>

        <form id={formId} onSubmit={handleSubmit}>
          <AvatarSection {...props} />
          {props.missingProfileRequirements?.includes("profile_picture") && (
            <p className="mb-5 text-sm text-content-dimmed">{t("Company policy requires a profile picture.")}</p>
          )}

          <div className="space-y-5">
            <div className="grid gap-4 sm:grid-cols-2">
              <Textfield
                label={translationText(t("Name"))}
                value={props.fullName}
                onChange={(e) => props.onFullNameChange(e.target.value)}
                testId="name"
                required
              />

              <Textfield
                label={translationText(t("Title in Company"))}
                value={props.title}
                onChange={(e) => props.onTitleChange(e.target.value)}
                testId="title"
              />
            </div>

            {props.isCurrentUser && (
              <div data-test-id="about-me">
                <label className="font-bold text-sm mb-1 block">{t("About me")}</label>
                <AboutMeEditor
                  value={props.aboutMe}
                  onChange={props.onAboutMeChange}
                  handlers={props.richTextHandlers}
                  localDraftKey={props.localDraftKeyBase ? `${props.localDraftKeyBase}:about-me` : undefined}
                />
              </div>
            )}

            <div>
              <label className="font-bold text-sm mb-1 block">{managerLabel}</label>
              <PersonField
                person={props.manager}
                setPerson={props.onManagerChange}
                searchData={props.managerSearch}
                testId="manager"
                variant="form-field"
                emptyStateMessage={translationText(t("Select manager"))}
              />
              {props.missingProfileRequirements?.includes("manager") && (
                <p className="mt-2 text-sm text-content-dimmed">{t("Company policy requires you to select a manager.")}</p>
              )}
            </div>
          </div>
        </form>
        {props.isCurrentUser && props.contactDetails && <div className="mt-8">{props.contactDetails}</div>}

        <div className="mt-8 flex flex-wrap justify-end gap-2">
          {props.onCancel && (
            <SecondaryButton type="button" onClick={props.onCancel} disabled={props.isSubmitting}>
              {t("Cancel")}
            </SecondaryButton>
          )}

          <PrimaryButton type="submit" form={formId} loading={props.isSubmitting} testId="submit">
            {t("Save Changes")}
          </PrimaryButton>
        </div>
      </div>
    </Page>
  );
}

function AboutMeEditor({
  value,
  onChange,
  handlers,
  localDraftKey,
}: {
  value: any;
  onChange: (value: any) => void;
  handlers: RichEditorHandlers;
  localDraftKey?: string;
}) {
  const { t } = useTranslation();
  const editor = useEditor({
    handlers,
    placeholder: translationText(t("Share a short bio, what you work on, or anything you'd like others to know.")),
    onUpdate: ({ json }) => onChange(json),
    content: value,
    localDraft: { key: localDraftKey },
  });

  React.useEffect(() => {
    if (editor.editor && !editor.localDraftRestored) {
      editor.editor.commands.setContent(value, { emitUpdate: false });
    }
  }, [editor.editor, editor.localDraftRestored]);

  React.useEffect(() => {
    if (!editor.editor || !editor.localDraftRestored) return;

    onChange(editor.editor.getJSON());
  }, [editor.editor, editor.localDraftRestored]);

  return <Editor editor={editor} compactToolbar variant="form-field" />;
}

function AvatarSection(props: ProfileEditPage.Props) {
  const { t } = useTranslation();
  const fileInputRef = React.useRef<HTMLInputElement | null>(null);

  const handleFileSelect = React.useCallback(() => {
    fileInputRef.current?.click();
  }, []);

  const handleFileChange = React.useCallback(
    async (event: React.ChangeEvent<HTMLInputElement>) => {
      const file = event.target.files?.[0];
      if (!file || !props.onAvatarUpload) return;

      await props.onAvatarUpload(file);

      if (fileInputRef.current) {
        fileInputRef.current.value = "";
      }
    },
    [props.onAvatarUpload],
  );
  const handleChangePhotoClick = React.useCallback(() => {
    if (props.avatarUploading) return;
    handleFileSelect();
  }, [props.avatarUploading, handleFileSelect]);

  const handleRemovePhotoClick = React.useCallback(() => {
    if (props.avatarUploading) return;
    props.onAvatarRemove?.();
  }, [props.avatarUploading, props.onAvatarRemove]);

  const previewPerson = {
    ...props.person,
    avatarUrl: props.person.avatarUrl ?? "",
  };

  return (
    <div className="mb-6">
      <div className="relative w-fit">
        <Avatar person={previewPerson} size="xxlarge" />

        {props.canChangeAvatar && (
          <Menu
            size="tiny"
            align="start"
            testId="profile-avatar-menu"
            triggerIcon={IconCamera}
            ariaLabel={t("Change photo")}
            triggerClassName="absolute -bottom-0.5 -end-0.5 grid size-8 place-items-center border border-surface-outline bg-surface-base shadow-sm ring-2 ring-surface-base transition-colors [&_svg]:size-4"
          >
            <MenuActionItem onClick={handleChangePhotoClick} testId="profile-avatar-menu-change">
              {t("Change photo")}
            </MenuActionItem>
            <MenuActionItem
              onClick={handleRemovePhotoClick}
              danger
              hidden={!props.person.avatarUrl}
              testId="profile-avatar-menu-remove"
            >
              {t("Remove photo")}
            </MenuActionItem>
          </Menu>
        )}
      </div>

      {props.canChangeAvatar && (props.avatarUploading || props.avatarError) && (
        <div className="mt-4 space-y-2">
          {props.avatarUploading && (
            <p className="text-sm text-content-dimmed">
              {props.avatarUploadProgress !== null
                ? t("Uploading {{progress}}%", { progress: props.avatarUploadProgress })
                : t("Saving...")}
            </p>
          )}

          {props.avatarError && <p className="text-sm text-callout-error-content">{props.avatarError}</p>}
        </div>
      )}

      {props.canChangeAvatar && (
        <input ref={fileInputRef} type="file" accept="image/*" className="hidden" onChange={handleFileChange} />
      )}
    </div>
  );
}
