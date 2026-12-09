import * as React from "react";

import RichContent from "../RichContent";
import { Editor, useEditor } from "../RichEditor";
import { prepareLocalDraftSave } from "../RichEditor/localDrafts";
import classNames from "../utils/classnames";
import { useFieldError, useFieldValue, useFormContext } from "./context";
import { InputField } from "./FieldGroup";
import { getValueAtPath } from "./path";
import { useValidation, validateRichContentPresence } from "./validation";
import type { RichTextAreaProps } from "./types";

const DEFAULTS = {
  required: false,
  horizontalPadding: "px-3",
  verticalPadding: "py-2",
  fontSize: "text-base",
  fontWeight: "font-medium",
  height: "min-h-[250px]",
};

type ResolvedRichTextAreaProps = RichTextAreaProps & typeof DEFAULTS;

export function RichTextArea(props: RichTextAreaProps) {
  const resolvedProps = { ...DEFAULTS, ...props };
  const error = useFieldError(resolvedProps.field);

  useValidation(resolvedProps.field, validateRichContentPresence(resolvedProps.required));

  return (
    <InputField
      field={resolvedProps.field}
      label={resolvedProps.label}
      error={error}
      hidden={resolvedProps.hidden}
      required={resolvedProps.required}
    >
      {resolvedProps.readonly ? (
        <ReadonlyContent {...resolvedProps} />
      ) : (
        <EditableContent {...resolvedProps} error={Boolean(error)} />
      )}
    </InputField>
  );
}

function ReadonlyContent(props: ResolvedRichTextAreaProps) {
  const [value] = useFieldValue(props.field);
  const className = classNames(contentClassName(props), {
    "rounded-lg border border-stroke-base": !props.hideBorder,
  });

  return (
    <div className={className}>
      <RichContent
        taskList={{ canEdit: false }}
        content={value}
        mentionedPersonLookup={props.richTextHandlers.mentionedPersonLookup}
      />
    </div>
  );
}

function EditableContent(props: ResolvedRichTextAreaProps & { error: boolean }) {
  const form = useFormContext();
  const [value, setValue] = useFieldValue(props.field);
  const registerDraftSave = form.actions.registerDraftSave;
  const field = props.field;
  const rebaseOnSave = props.rebaseLocalDraftOnSave;
  const draftKey = props.localDraftKey === undefined ? defaultLocalDraftKey(props.field) : props.localDraftKey;
  const skipNextContentSync = React.useRef(false);

  const editor = useEditor({
    content: value,
    placeholder: props.placeholder,
    className: contentClassName(props),
    handlers: props.richTextHandlers,
    localDraft: draftKey ? { key: draftKey } : { enabled: false },
    onBlur: ({ json }) => {
      skipNextContentSync.current = true;
      setValue(json);
    },
    onUpdate: ({ json }) => {
      skipNextContentSync.current = true;
      setValue(json);
    },
    onUploadStatusChange: (uploading) => {
      form.actions.setState(uploading ? "uploading" : "idle");
    },
  });

  React.useEffect(() => {
    if (!editor.editor || editor.localDraftRestored) {
      return;
    }

    if (skipNextContentSync.current) {
      skipNextContentSync.current = false;
      return;
    }

    editor.editor.commands.setContent(value, { emitUpdate: false });
  }, [editor.editor, editor.localDraftRestored, value]);

  React.useEffect(() => {
    if (!editor.editor || !editor.localDraftRestored) {
      return;
    }

    setValue(editor.editor.getJSON());
  }, [editor.editor, editor.localDraftRestored, setValue]);

  React.useEffect(() => {
    if (!draftKey) return;
    return registerDraftSave((submittedValues) => {
      return prepareLocalDraftSave({ key: draftKey, rebaseOnSave }, getValueAtPath(submittedValues, field));
    });
  }, [draftKey, field, rebaseOnSave, registerDraftSave]);

  return (
    <Editor
      editor={editor}
      hideToolbar={props.hideToolbar}
      hideBorder={props.hideBorder}
      padding="p-0"
      className={classNames({
        "border-red-500": props.error && !props.hideBorder,
      })}
    />
  );
}

function defaultLocalDraftKey(field: string): string | undefined {
  if (typeof window === "undefined") {
    return undefined;
  }

  return `form:${window.location.pathname}:${field}`;
}

function contentClassName(
  props: Pick<
    ResolvedRichTextAreaProps,
    "horizontalPadding" | "verticalPadding" | "fontSize" | "fontWeight" | "height"
  >,
) {
  return classNames(props.horizontalPadding, props.verticalPadding, props.fontSize, props.fontWeight, props.height);
}
