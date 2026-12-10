import { useTranslation } from "react-i18next";
import * as Popover from "../../Embedding/Popover";
import { IconChevronDown, IconDots, IconKeyboard } from "../../icons";
import * as React from "react";

import { AttachmentButton } from "./AttachmentButton";
import { BlockquoteButton } from "./BlockquoteButton";
import { BoldButton } from "./BoldButton";
import { BulletListButton } from "./BulletListButton";
import { HeadingButtons, HeadingMenu } from "./HeadingButtons";
import { ItalicButton } from "./ItalicButton";
import { LinkButton } from "./LinkButton";
import { NumberListButton } from "./NumberListButton";
import { TaskListButton } from "./TaskListButton";
import { TableButton } from "./TableButton";
import { RedoButton } from "./RedoButton";
import { StrikeButton } from "./StrikeButton";
import { UndoButton } from "./UndoButton";

import { useWindowSizeBreakpoints } from "../../utils/useWindowSizeBreakpoint";
import classNames from "../../utils/classnames";
import { useTipTapEditor, useUploadFile } from "../EditorContext";
import { LinkEditForm } from "../LinkEditForm";
import { CodeBlockButton } from "./CodeBlockButton";
import { ColorPicker } from "./ColorPicker";
import { DividerButton } from "./DividerButton";
import { MarkdownHelp, MarkdownHelpContent, markdownHelpPopoverClassName } from "./MarkdownHelp";
import { ToolbarButton } from "./ToolbarButton";
import { MermaidButton } from "./MermaidButton";

export function Toolbar({ compact, hideTopBorder }: { compact?: boolean; hideTopBorder?: boolean } = {}): JSX.Element {
  const size = useWindowSizeBreakpoints();
  const editor = useTipTapEditor();
  const isCompactToolbar = compact || size === "xs";

  return (
    <div className="sticky bg-surface-base z-10 rounded-t-lg top-0" data-test-id="rich-editor-toolbar">
      {isCompactToolbar ? <MobileToolbar hideTopBorder={hideTopBorder} /> : <DesktopToolbar />}
      <LinkEditForm editor={editor} />
    </div>
  );
}

function DesktopToolbar() {
  const editor = useTipTapEditor();
  const uploadFile = useUploadFile();

  return (
    <div className="flex items-start border-stroke-base border-b">
      <div className="flex flex-wrap items-center min-w-0">
        <BoldButton editor={editor} iconSize={20} />
        <ItalicButton editor={editor} iconSize={20} />
        <StrikeButton editor={editor} iconSize={20} />

        <Separator />

        <HeadingMenu editor={editor} />

        <Separator />
        <ColorPicker editor={editor} iconSize={18} />
        <Separator />

        <BulletListButton editor={editor} iconSize={20} />
        <NumberListButton editor={editor} iconSize={20} />
        <TaskListButton editor={editor} iconSize={20} />
        <TableButton editor={editor} iconSize={20} />
        <BlockquoteButton editor={editor} iconSize={20} />
        <CodeBlockButton editor={editor} iconSize={20} />

        <Separator />
        <LinkButton editor={editor} iconSize={20} />
        <Separator />
      </div>
      <DesktopExtraTools />

      <div className="flex shrink-0 items-center gap-1">
        {uploadFile ? (
          <>
            <AttachmentButton editor={editor} iconSize={20} />
            <Separator />
          </>
        ) : null}
        <UndoButton editor={editor} iconSize={20} />
        <RedoButton editor={editor} iconSize={20} />
      </div>
    </div>
  );
}

function DesktopExtraTools() {
  const editor = useTipTapEditor();
  const slotRef = React.useRef<HTMLDivElement>(null);
  const [collapsed, setCollapsed] = React.useState(false);

  React.useLayoutEffect(() => {
    const slot = slotRef.current;
    if (!slot) return;

    const measure = () => {
      // Diagram, divider, shortcuts, and the overflow trigger use the same icon button size.
      const button = slot.querySelector("button");
      if (button) setCollapsed(slot.clientWidth < 3 * button.offsetWidth);
    };

    measure();
    if (typeof ResizeObserver === "undefined") {
      window.addEventListener("resize", measure);
      return () => window.removeEventListener("resize", measure);
    }
    const observer = new ResizeObserver(measure);
    observer.observe(slot);
    return () => observer.disconnect();
  }, []);

  const tools = (
    <>
      <MermaidButton editor={editor} iconSize={20} tabIndex={collapsed ? 0 : -1} />
      <DividerButton editor={editor} iconSize={20} tabIndex={collapsed ? 0 : -1} />
    </>
  );

  return (
    <div ref={slotRef} className="min-w-[calc(20px+0.75rem)] flex-1">
      {collapsed ? (
        <MoreFormattingOptions>{tools}</MoreFormattingOptions>
      ) : (
        <div className="flex w-max items-center">
          {tools}
          <MarkdownHelp />
        </div>
      )}
    </div>
  );
}

function MobileToolbar({ hideTopBorder }: { hideTopBorder?: boolean }) {
  const editor = useTipTapEditor();
  const uploadFile = useUploadFile();

  return (
    <div className={classNames("flex items-center gap-3 border-b border-stroke-base", !hideTopBorder && "border-t")}>
      <div className="flex justify-between items-center w-full min-w-0">
        <div className="flex flex-1 items-center min-w-0" data-test-id="rich-editor-primary-controls">
          <BoldButton editor={editor} iconSize={20} />
          <ItalicButton editor={editor} iconSize={20} />
          <StrikeButton editor={editor} iconSize={20} />
          {uploadFile ? <AttachmentButton editor={editor} iconSize={20} /> : null}
        </div>

        <div className="flex shrink-0 items-center">
          <MoreFormattingOptions compact>
            <TableButton editor={editor} iconSize={20} tabIndex={0} />
            <HeadingButtons editor={editor} iconSize={20} />
            <ColorPicker editor={editor} iconSize={18} />
            <BulletListButton editor={editor} iconSize={20} />
            <TaskListButton editor={editor} iconSize={20} />
            <NumberListButton editor={editor} iconSize={20} />
            <BlockquoteButton editor={editor} iconSize={20} />
            <CodeBlockButton editor={editor} iconSize={20} />
            <MermaidButton editor={editor} iconSize={20} />
            <DividerButton editor={editor} iconSize={20} />
            <LinkButton editor={editor} iconSize={20} />
            <UndoButton editor={editor} iconSize={20} />
            <RedoButton editor={editor} iconSize={20} />
          </MoreFormattingOptions>
        </div>
      </div>
    </div>
  );
}

function MoreFormattingOptions({
  children,
  compact = false,
}: React.PropsWithChildren<{ compact?: boolean }>): JSX.Element {
  const { t } = useTranslation();
  const [showMarkdownHelp, setShowMarkdownHelp] = React.useState(false);
  const [open, setOpen] = React.useState(false);
  const helpTitleId = React.useId();
  const contentRef = React.useRef<HTMLDivElement>(null);

  React.useEffect(() => {
    if (showMarkdownHelp) contentRef.current?.focus();
  }, [showMarkdownHelp]);

  return (
    <Popover.Root
      onOpenChange={(open) => {
        setOpen(open);
        if (!open) setShowMarkdownHelp(false);
      }}
    >
      <Popover.Trigger asChild>
        <ToolbarButton
          title={t("More formatting options")}
          tooltipDisabled={open}
          testId="rich-editor-overflow"
          tabIndex={compact ? 0 : -1}
        >
          {compact ? <IconChevronDown size={20} /> : <IconDots size={20} />}
        </ToolbarButton>
      </Popover.Trigger>
      <Popover.Portal>
        <Popover.Content
          ref={contentRef}
          onOpenAutoFocus={(event) => {
            if (compact) return;
            event.preventDefault();
            contentRef.current?.focus();
          }}
          aria-label={showMarkdownHelp ? undefined : t("More formatting options")}
          aria-labelledby={showMarkdownHelp ? helpTitleId : undefined}
          align="end"
          collisionPadding={8}
          className={
            showMarkdownHelp
              ? markdownHelpPopoverClassName
              : "z-[100] p-2 max-w-[calc(100vw-1rem)] bg-surface-base rounded-lg shadow-lg border border-stroke-base"
          }
        >
          {showMarkdownHelp ? (
            <MarkdownHelpContent titleId={helpTitleId} />
          ) : (
            <>
              <div className="flex flex-wrap gap-1">{children}</div>
              <div className="mt-2 border-t border-stroke-base pt-2">
                <ToolbarButton
                  title={t("Markdown shortcuts")}
                  aria-label={t("Markdown shortcuts")}
                  testId="toolbar-button-markdown-shortcuts"
                  tabIndex={0}
                  className="flex w-full items-center gap-2 text-left"
                  onMouseDown={(event) => event.preventDefault()}
                  onClick={() => setShowMarkdownHelp(true)}
                >
                  <IconKeyboard size={20} className="shrink-0" />
                  {t("Markdown shortcuts")}
                </ToolbarButton>
              </div>
            </>
          )}
        </Popover.Content>
      </Popover.Portal>
    </Popover.Root>
  );
}

function Separator(): React.ReactElement {
  return <div className="border-l border-stroke-base h-4 mx-0.5" />;
}
