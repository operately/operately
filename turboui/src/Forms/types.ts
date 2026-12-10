import type * as React from "react";

import type { BaseButtonProps } from "../Button";
import type { RichEditorHandlers } from "../RichEditor/useEditor";

export type FormStatus = "idle" | "uploading" | "validating" | "submitting";
export type FormValues = Record<string, unknown>;
export type FormErrors = Record<string, string>;
export type AddErrorFn = (field: string, message: string) => void;
export type FormValueUpdater<T> = T | ((currentValue: T | undefined) => T);
export type FieldValidation = (field: string, value: unknown, addError: AddErrorFn) => void;
export type PrepareDraftSave = (submittedValues: FormValues) => (() => void) | undefined;

export interface FormState<T extends FormValues = FormValues> {
  values: T;
  state: FormStatus;
  trigger?: string;
  errors: FormErrors;
  hasErrors: boolean;
  hasCancel: boolean;
  lastSubmitSucceededAt?: number;
  actions: {
    clearErrors: () => void;
    addErrors: (errors: FormErrors) => void;
    removeErrors: (keys: string[]) => void;
    submit: (attrs?: unknown) => Promise<void>;
    cancel: () => Promise<void>;
    reset: () => void;
    registerDraftSave: (prepare: PrepareDraftSave) => () => void;
    addValidation: (field: string, validation: FieldValidation) => void;
    removeValidation: (field: string, validation: FieldValidation) => void;
    getValue: <TValue = unknown>(field: string) => TValue | undefined;
    setValue: <TValue = unknown>(field: string, value: FormValueUpdater<TValue>) => void;
    setState: (state: FormStatus) => void;
    setTrigger: React.Dispatch<React.SetStateAction<string | undefined>>;
  };
}

export interface UseFormOptions<T extends FormValues> {
  fields: T;
  validate?: (addError: AddErrorFn) => void;
  submit: (attrs?: unknown) => Promise<void | boolean> | void | boolean;
  cancel?: () => Promise<void> | void;
  onChange?: (args: { newValues: T; field: string | null }) => void;
  onError?: (error: any) => void;
}

export interface FormProps<T extends FormValues = FormValues> {
  form: FormState<T>;
  testId?: string;
  className?: string;
  children: React.ReactNode;
  preventSubmitOnEnter?: boolean;
}

export interface FieldGroupProps {
  layout?: FieldGroupLayoutType;
  layoutOptions?: FieldGroupLayoutOptions;
  children: React.ReactNode;
}

export type FieldGroupLayoutType = "horizontal" | "vertical" | "grid";

export interface FieldGroupVerticalOptions {}

export interface FieldGroupHorizontalOptions {
  ratio: "1:1" | "1:2" | "1:3" | "1:4" | "1:5" | "2:1" | "3:1" | "4:1" | "5:1";
  dividers: boolean;
}

export interface FieldGroupGridOptions {
  columns: number;
  gridTemplateColumns?: string;
}

export type FieldGroupLayoutOptions = FieldGroupHorizontalOptions | FieldGroupVerticalOptions | FieldGroupGridOptions;

export interface InputFieldProps {
  field: string;
  children: React.ReactNode;
  label?: string | React.ReactNode;
  labelAction?: React.ReactNode;
  labelIcon?: React.ReactNode;
  required?: boolean;
  hidden?: boolean;
  error?: string;
}

export interface TextInputProps {
  field: string;
  label?: string;
  testId?: string;
  autoFocus?: boolean;
  hidden?: boolean;
  required?: boolean;
  minLength?: number;
  maxLength?: number;
  placeholder?: string;
  inputMode?: React.InputHTMLAttributes<HTMLInputElement>["inputMode"];
  onBlur?: React.FocusEventHandler<HTMLInputElement>;
  onChange?: React.ChangeEventHandler<HTMLInputElement>;
  onEnter?: (event: React.KeyboardEvent) => void;
  okSign?: boolean;
}

export interface DateInputProps {
  field: string;
  label?: string;
  testId?: string;
  hidden?: boolean;
  required?: boolean;
  requiredMessage?: string;
}

export interface SubmitProps {
  disabled?: boolean;
  cancelDisabled?: boolean;
  saveText?: string;
  cancelText?: string;
  layout?: "left" | "centered";
  buttonSize?: BaseButtonProps["size"];
  submitOnEnter?: boolean;
  className?: string;
  containerClassName?: string;
  testId?: string;
}

export interface SubmitButtonProps {
  name: string;
  text: string;
  onClick: (attrs: unknown) => void;
  buttonSize?: BaseButtonProps["size"];
  primary?: boolean;
  className?: string;
}

export interface SelectBoxOption {
  label: string;
  value: string | number;
}

export interface SelectBoxProps {
  field: string;
  label?: string;
  labelIcon?: React.ReactNode;
  hidden?: boolean;
  placeholder?: string;
  options: SelectBoxOption[];
  portalMenu?: boolean;
  searchable?: boolean;
  maxMenuHeight?: number;
  required?: boolean;
}

export type SelectStatusOption = "on_track" | "caution" | "pending" | "off_track";

export interface SelectStatusProps {
  field: string;
  options: SelectStatusOption[];
  reviewer?: { fullName: string } | null;
  label?: string;
}

export interface SelectPersonPerson {
  id: string;
  fullName: string;
  avatarUrl: string | null;
  title?: string | null;
}

export type SelectPersonSearchFn = (query: string) => Promise<SelectPersonPerson[]>;

export interface SelectPersonProps {
  field: string;
  searchFn: SelectPersonSearchFn;
  label?: string;
  hidden?: boolean;
  allowEmpty?: boolean;
  emptyLabel?: string;
  exclude?: SelectPersonPerson[];
  default?: SelectPersonPerson | null;
  required?: boolean;
  autoFocus?: boolean;
  // Portal the option menu to <body> so it is not clipped by overflow/scroll
  // boundaries (e.g. a Modal's `overflow-auto`). Off by default because portaling
  // breaks callers that locate options inside the field root (feature tests).
  portalMenu?: boolean;
}

export interface SelectGoalGoal {
  id: string;
  name: string;
  parentGoalId?: string | null;
  isClosed?: boolean | null;
}

export interface SelectGoalProps {
  field: string;
  goals: SelectGoalGoal[];
  label?: string;
  required?: boolean;
  allowCompanyWide?: boolean;
}

export interface RichTextAreaProps {
  field: string;
  richTextHandlers: RichEditorHandlers;
  label?: string;
  hidden?: boolean;
  placeholder?: string;
  hideBorder?: boolean;
  required?: boolean;
  height?: string;
  horizontalPadding?: string;
  verticalPadding?: string;
  fontSize?: string;
  fontWeight?: string;
  showToolbarTopBorder?: boolean;
  readonly?: boolean;
  hideToolbar?: boolean;
  localDraftKey?: string | null;
  /** Set when reopening the field loads the saved content under the same draft key. */
  rebaseLocalDraftOnSave?: boolean;
}

export interface PasswordInputProps {
  field: string;
  label?: string | React.ReactNode;
  labelAction?: React.ReactNode;
  required?: boolean;
  placeholder?: string;
  minLength?: number;
  maxLength?: number;
  noAutofill?: boolean;
  okSign?: boolean;
  testId?: string;
}

export interface NumberInputProps {
  field: string;
  step?: number | "any";
  label?: string;
  autoFocus?: boolean;
  placeholder?: string;
  hidden?: boolean;
  required?: boolean;
  onEnter?: (event: React.KeyboardEvent) => void;
  testId?: string;
  okSign?: boolean;
}

export interface FormOption {
  value: string;
  label: string;
}

export interface CheckboxInputProps {
  field: string;
  label?: string;
  hidden?: boolean;
  options: FormOption[];
}

export interface RadioButtonsProps {
  field: string;
  label?: string;
  hidden?: boolean;
  options: (FormOption & { icon?: React.ReactNode })[];
  containerClass?: string;
  variant?: "default" | "cards";
}

export interface TitleInputProps {
  field: string;
  autoFocus?: boolean;
  placeholder?: string;
  minLength?: number;
  maxLength?: number;
  testId?: string;
  readonly?: boolean;
  errorMessage?: string;
  fontBold?: boolean;
}

export interface FormErrorProps {
  message?: string;
  when?: boolean;
  className?: string;
}

export interface AccessSelectorsProps {
  fieldPrefix?: string;
  showSpaceAccess?: boolean;
  noAccessValue?: number;
}
