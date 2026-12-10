import IconBrandTeams from "@tabler/icons-react/dist/esm/icons/IconBrandTeams.mjs";
import IconBrandTelegram from "@tabler/icons-react/dist/esm/icons/IconBrandTelegram.mjs";
import IconBrandWhatsapp from "@tabler/icons-react/dist/esm/icons/IconBrandWhatsapp.mjs";
import IconPhone from "@tabler/icons-react/dist/esm/icons/IconPhone.mjs";
import React from "react";
import { useTranslation } from "react-i18next";

import type { ProfileContactMethod, ProfileContactMethodInput, ProfileContactMethodType } from "../ApiTypes";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { ErrorMessage } from "../Forms";
import { IconBrandDiscordFilled, IconBrandSlack, IconLink, IconMail, IconMessageCircle, IconPlus } from "../icons";
import { DimmedActionLink, DivLink } from "../Link";
import { Menu, MenuActionItem } from "../Menu";
import { DragHandle, DropIndicator, useSortableItem, useSortableList } from "../utils/PragmaticDragAndDrop";
import { ContactMethodForm } from "./ContactMethodForm";
import { contactMethodLink } from "./contactMethodLink";
import { useContactMethodNames } from "./useContactMethodNames";

const methodIcons: Record<ProfileContactMethodType, React.ComponentType<{ size?: number }>> = {
  phone: IconPhone,
  email: IconMail,
  slack: IconBrandSlack,
  whatsapp: IconBrandWhatsapp,
  telegram: IconBrandTelegram,
  signal: IconMessageCircle,
  discord: IconBrandDiscordFilled,
  microsoft_teams: IconBrandTeams,
  other: IconLink,
};

export interface ProfileContactDetailsProps {
  methods: ProfileContactMethod[];
  loading?: boolean;
  failed?: boolean;
  busy?: boolean;
  onSave?: (
    methods: ProfileContactMethodInput[],
    options?: { optimisticOrder: ProfileContactMethod[] },
  ) => Promise<boolean>;
}

export function ProfileContactDetails({ methods, loading, failed, busy, onSave }: ProfileContactDetailsProps) {
  const { t } = useTranslation();
  const contactNames = useContactMethodNames();
  const [editor, setEditor] = React.useState<{
    method: ProfileContactMethod | "new";
    methods: ProfileContactMethod[];
    save: NonNullable<ProfileContactDetailsProps["onSave"]>;
  } | null>(null);

  const listScope = React.useId();
  const canReorder = Boolean(onSave) && methods.length > 1;

  const sortableItems = React.useMemo(
    () => (canReorder ? methods.map(({ id }, index) => ({ id, index })) : []),
    [canReorder, methods],
  );

  const reorderMethod = React.useCallback(
    (id: string, newIndex: number) => {
      const originalIndex = methods.findIndex((method) => method.id === id);
      if (
        !onSave ||
        busy ||
        originalIndex < 0 ||
        newIndex < 0 ||
        newIndex >= methods.length ||
        newIndex === originalIndex
      )
        return;

      const reordered = [...methods];
      const [movingMethod] = reordered.splice(originalIndex, 1);
      if (!movingMethod) return;
      reordered.splice(newIndex, 0, movingMethod);
      void onSave(reordered.map(methodInput), { optimisticOrder: reordered });
    },
    [busy, methods, onSave],
  );

  useSortableList(sortableItems, reorderMethod);

  if (!methods.length && !onSave && !loading && !failed) return null;

  function openEditor(method: ProfileContactMethod | "new") {
    if (!onSave) return;
    setEditor({ method, methods, save: onSave });
  }

  function removeMethod(id: string) {
    void onSave?.(methods.filter((method) => method.id !== id).map(methodInput));
  }

  async function saveMethod(method: ProfileContactMethodInput) {
    if (!editor) return;
    const updated = editor.methods.map((existing) => (existing.id === method.id ? method : methodInput(existing)));
    const saved = await editor.save(method.id ? updated : [...updated, method]);
    if (saved) setEditor(null);
  }

  return (
    <section data-test-id="profile-contact-details">
      <h2 className="mb-2 text-sm font-semibold">{t("Contact details")}</h2>
      {loading && <p className="text-sm text-content-dimmed">{t("Loading...")}</p>}
      {failed && <ErrorMessage error={t("Could not load contact details.")} />}
      {methods.length > 0 && (
        <ul className="max-w-xl space-y-1">
          {methods.map((method, index) => (
            <ContactMethodRow
              key={method.id}
              method={method}
              name={method.label || contactNames[method.type]}
              index={index}
              scope={listScope}
              busy={busy}
              onReorder={canReorder ? reorderMethod : undefined}
              onEdit={onSave ? () => openEditor(method) : undefined}
              onRemove={onSave ? () => removeMethod(method.id) : undefined}
            />
          ))}
        </ul>
      )}
      {onSave && (
        <DimmedActionLink
          disabled={busy}
          testId="add-contact-method"
          onClick={() => openEditor("new")}
          underline="hover"
          className="mt-2 inline-flex min-h-8 items-center gap-1.5 text-sm font-medium"
        >
          <IconPlus size={15} aria-hidden="true" />
          {t("Add contact method")}
        </DimmedActionLink>
      )}
      {editor && (
        <ContactMethodForm
          initial={editor.method === "new" ? undefined : methodInput(editor.method)}
          busy={busy}
          onClose={() => setEditor(null)}
          onSave={saveMethod}
        />
      )}
    </section>
  );
}

interface ContactMethodRowProps {
  method: ProfileContactMethod;
  name: string;
  index: number;
  scope: string;
  busy?: boolean;
  onReorder?: (id: string, index: number) => void;
  onEdit?: () => void;
  onRemove?: () => void;
}

function ContactMethodRow({ method, name, index, scope, busy, onReorder, onEdit, onRemove }: ContactMethodRowProps) {
  const { t } = useTranslation();
  const { ref, dragHandleRef, closestEdge, isDragging } = useSortableItem<HTMLLIElement>({
    itemId: method.id,
    index,
    scope,
    disabled: busy || !onReorder,
  });

  function handleReorderKey(event: React.KeyboardEvent) {
    if (event.key !== "ArrowUp" && event.key !== "ArrowDown") return;
    event.preventDefault();
    onReorder?.(method.id, index + (event.key === "ArrowUp" ? -1 : 1));
  }

  return (
    <li
      ref={ref}
      className={`relative -mx-2 flex items-start gap-2 rounded-lg px-2 py-2 sm:items-center ${isDragging ? "opacity-50" : ""}`}
    >
      {onReorder && (
        <span
          ref={dragHandleRef as React.RefObject<HTMLSpanElement>}
          onKeyDown={handleReorderKey}
          title={t("Drag to reorder.")}
        >
          <UnstyledButton
            ariaLabel={t("Reorder {{name}}", { name: method.label || method.value })}
            aria-keyshortcuts="ArrowUp ArrowDown"
            className="flex h-8 w-6 cursor-grab items-center justify-center rounded hover:bg-surface-dimmed active:cursor-grabbing"
          >
            <DragHandle isDragging={isDragging} className="opacity-100" />
          </UnstyledButton>
        </span>
      )}
      <ContactMethod method={method} name={name} />
      {onEdit && onRemove && (
        <Menu
          ariaLabel={t("Actions for {{name}}", { name: method.label || method.value })}
          testId="contact-method-actions"
          readonly={busy}
          align="end"
        >
          <MenuActionItem onClick={onEdit}>{t("Edit")}</MenuActionItem>
          <MenuActionItem danger onClick={onRemove}>
            {t("Remove")}
          </MenuActionItem>
        </Menu>
      )}
      {closestEdge && !isDragging && <DropIndicator edge={closestEdge} />}
    </li>
  );
}

function ContactMethod({ method, name }: { method: ProfileContactMethod; name: string }) {
  const Icon = methodIcons[method.type];
  const href = contactMethodLink(method);

  return (
    <div className="flex min-w-0 flex-1 items-start gap-2.5 sm:items-center">
      <span
        className="flex h-8 w-8 shrink-0 items-center justify-center rounded-md bg-surface-dimmed text-content-dimmed"
        aria-hidden="true"
      >
        <Icon size={16} />
      </span>
      <div className="min-w-0 text-sm leading-snug">
        <div className="font-medium [overflow-wrap:anywhere]">{name}</div>
        {href ? (
          <DivLink
            to={href}
            external
            className="text-link-base underline-offset-2 [overflow-wrap:anywhere] hover:underline focus-visible:underline"
          >
            {method.value}
          </DivLink>
        ) : (
          <span className="[overflow-wrap:anywhere]">{method.value}</span>
        )}
      </div>
    </div>
  );
}

function methodInput(method: ProfileContactMethod): ProfileContactMethodInput {
  return {
    id: method.id,
    type: method.type,
    label: method.label,
    value: method.value,
  };
}
