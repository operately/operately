import type { Editor } from "@tiptap/core";
import React from "react";
import { useTranslation } from "react-i18next";
import { Menu, MenuActionItem } from "../../Menu";
import { IconChevronDown, IconH2, IconH3, IconH4, IconHeading } from "../../icons";
import classNames from "../../utils/classnames";
import { ToolbarButton } from "./ToolbarButton";
import { EDITOR_HEADING_LEVELS } from "../extensions/Heading";
import { ToolbarToggleButton } from "./ToolbarToggleButton";

const HEADING_ICONS = { 2: IconH2, 3: IconH3, 4: IconH4 };

export function HeadingButtons({ editor, iconSize }: { editor: Editor; iconSize: number }): JSX.Element {
  const { t } = useTranslation();
  return (
    <>
      {EDITOR_HEADING_LEVELS.map((level) => {
        const Icon = HEADING_ICONS[level];

        return (
          <ToolbarToggleButton
            key={level}
            onClick={() => editor.chain().focus().toggleHeading({ level }).run()}
            isActive={editor.isActive("heading", { level })}
            title={t("Heading {{level}}", { level })}
          >
            <Icon size={iconSize} />
          </ToolbarToggleButton>
        );
      })}
    </>
  );
}

export function HeadingMenu({ editor }: { editor: Editor }) {
  const { t } = useTranslation();
  const [open, setOpen] = React.useState(false);
  const activeLevel = EDITOR_HEADING_LEVELS.find((level) => editor.isActive("heading", { level }));
  const Icon = activeLevel ? HEADING_ICONS[activeLevel] : IconHeading;

  return (
    <Menu
      size="tiny"
      align="start"
      onOpenChange={setOpen}
      contentProps={{ onEscapeKeyDown: () => editor.commands.focus() }}
      onCloseAutoFocus={(event) => event.preventDefault()}
      customTrigger={
        <ToolbarButton
          title={t("Heading")}
          tooltipDisabled={open}
          className={classNames("flex items-center", activeLevel && "bg-toggle-active")}
        >
          <Icon size={20} />
          <IconChevronDown size={12} />
        </ToolbarButton>
      }
    >
      {EDITOR_HEADING_LEVELS.map((level) => (
        <MenuActionItem
          key={level}
          icon={HEADING_ICONS[level]}
          className={activeLevel === level ? "bg-toggle-active" : undefined}
          onClick={() => editor.chain().focus().toggleHeading({ level }).run()}
        >
          {t("Heading {{level}}", { level })}
        </MenuActionItem>
      ))}
    </Menu>
  );
}
