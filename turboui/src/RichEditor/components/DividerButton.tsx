import type { Editor } from "@tiptap/core";
import { useTranslation } from "react-i18next";
import * as React from "react";

import { IconMinus } from "../../icons";

import { ToolbarButton } from "./ToolbarButton";

export function DividerButton({
  editor,
  iconSize,
  tabIndex,
}: {
  editor: Editor;
  iconSize: number;
  tabIndex?: number;
}): JSX.Element {
  const { t } = useTranslation();
  return (
    <ToolbarButton
      tabIndex={tabIndex}
      onClick={() => editor.chain().focus().setHorizontalRule().run()}
      title={t("Divider")}
    >
      <IconMinus size={iconSize} />
    </ToolbarButton>
  );
}
