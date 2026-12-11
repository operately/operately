import React from "react";

import { Toolbar } from "./components/Toolbar";
import { TableControls } from "./components/TableControls";
import { bindLinkKeyboard } from "./components/editorKeyboard";
import { EditorContext, TipTapEditorContent } from "./EditorContext";
import { LinkEditForm } from "./LinkEditForm";
import { EditorState } from "./useEditor";
import classNames from "../utils/classnames";

export { useEditor } from "./useEditor";
export type { MentionedPersonLookupFn } from "./useEditor";
export { hasLocalDraft } from "./localDrafts";
export type { TaskListInteraction, TaskItemChange } from "./taskLists";

interface EditorProps {
  editor: EditorState;
  className?: string;
  hideBorder?: boolean;
  hideToolbar?: boolean;
  compactToolbar?: boolean;
  variant?: "form-field";
  padding?: string;
}

//
// Use this component to render the editor in the editor mode.
// It will render the editor with the toolbar and the content area.
// It will also provide the editor context to the children components.
//
// Usage:
//
// const editor = useEditor({...})
//
// <Editor editor={editor} />
//
export function Editor(props: EditorProps) {
  return (
    <EditorContext.Provider value={props.editor}>
      <EditorContent {...props} />
    </EditorContext.Provider>
  );
}

function EditorContent(props: EditorProps): JSX.Element {
  const { editor, setLinkEditActive } = props.editor;

  React.useEffect(() => {
    if (!editor || editor.isDestroyed) return;

    return bindLinkKeyboard(editor.view.dom, (event) => {
      if (event.defaultPrevented || !editor.isEditable || !editor.view.hasFocus()) return;
      setLinkEditActive(true);
      return false;
    });
  }, [editor, setLinkEditActive]);

  const handleFocus = () => {
    // Focus the editor if it's not already focused and is editable
    if (editor && !editor.isFocused && editor.isEditable) {
      editor.commands.focus();
    }
  };

  const className = classNames(
    "min-w-0",
    {
      "border rounded-lg": !props.hideBorder,
      "border-stroke-base": !props.hideBorder && props.variant === "form-field",
      "border-surface-outline": !props.hideBorder && props.variant !== "form-field",
    },
    props.className,
  );
  const contentClassName = classNames("min-h-[100px]", props.padding ?? "p-3");

  return (
    <div className={className}>
      {props.hideToolbar ? (
        <LinkEditForm editor={editor} />
      ) : (
        <Toolbar compact={props.compactToolbar} hideTopBorder={props.variant === "form-field" && !props.hideBorder} />
      )}

      <div onClick={handleFocus} className="ProseMirror cursor-text text-content-accent relative">
        <TipTapEditorContent className={contentClassName} />
        <TableControls />
      </div>
    </div>
  );
}

//
// Use this component to render the rich content in the read-only mode.
// It will render the content only without borders, toolbar, and other editor features.
// It will also provide the editor context to the children components.
//
export function Content({ editor, className = "" }: EditorProps): JSX.Element {
  return (
    <EditorContext.Provider value={editor}>
      <div className={"ProseMirror " + className}>
        <TipTapEditorContent />
      </div>
    </EditorContext.Provider>
  );
}

export type { InlineCommentRange, InlineCommentSelection, InlineCommentsOptions } from "./extensions/InlineComments";
