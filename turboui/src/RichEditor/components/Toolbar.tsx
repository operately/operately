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

// Groups move into More in this order, independently of their position on the toolbar.
const overflowOrder = [
  "extras",
  "quoteAndCode",
  "highlight",
  "history",
  "lists",
  "heading",
  "taskListAndTable",
  "link",
] as const;
type ToolGroup = (typeof overflowOrder)[number];

function DesktopToolbar() {
  const editor = useTipTapEditor();
  const uploadFile = useUploadFile();
  const rowRef = React.useRef<HTMLDivElement>(null);
  const overflow = useToolbarOverflow(rowRef);
  const extrasInMenu = overflow.includes("extras");

  const groups: Record<ToolGroup, React.ReactNode> = {
    heading: overflow.includes("heading") ? (
      <HeadingButtons editor={editor} iconSize={20} />
    ) : (
      <HeadingMenu editor={editor} />
    ),
    highlight: <ColorPicker editor={editor} iconSize={18} />,
    lists: (
      <>
        <BulletListButton editor={editor} iconSize={20} />
        <NumberListButton editor={editor} iconSize={20} />
      </>
    ),
    taskListAndTable: (
      <>
        <TaskListButton editor={editor} iconSize={20} />
        <TableButton editor={editor} iconSize={20} tabIndex={overflow.includes("taskListAndTable") ? 0 : -1} />
      </>
    ),
    quoteAndCode: (
      <>
        <BlockquoteButton editor={editor} iconSize={20} />
        <CodeBlockButton editor={editor} iconSize={20} />
      </>
    ),
    link: <LinkButton editor={editor} iconSize={20} />,
    extras: (
      <>
        <MermaidButton editor={editor} iconSize={20} tabIndex={extrasInMenu ? 0 : -1} />
        <DividerButton editor={editor} iconSize={20} tabIndex={extrasInMenu ? 0 : -1} />
        {!extrasInMenu && <MarkdownHelp />}
      </>
    ),
    history: (
      <>
        <UndoButton editor={editor} iconSize={20} />
        <RedoButton editor={editor} iconSize={20} />
      </>
    ),
  };

  function inlineGroup(name: ToolGroup, separator?: React.ReactNode) {
    if (overflow.includes(name)) return null;
    return (
      <div data-tool-group={name} className="flex shrink-0 items-center">
        {separator}
        {groups[name]}
      </div>
    );
  }

  return (
    <div ref={rowRef} className="flex items-center border-stroke-base border-b">
      <div data-tool-group="basic" className="flex shrink-0 items-center">
        <BoldButton editor={editor} iconSize={20} />
        <ItalicButton editor={editor} iconSize={20} />
        <StrikeButton editor={editor} iconSize={20} />
      </div>
      {inlineGroup("heading", <Separator />)}
      {inlineGroup("highlight", <Separator />)}
      {inlineGroup("lists", <Separator />)}
      {inlineGroup("taskListAndTable")}
      {inlineGroup("quoteAndCode")}
      {inlineGroup("link", <Separator />)}
      {inlineGroup("extras", <Separator />)}
      <div data-tool-group="attachment" className="ml-auto flex shrink-0 items-center">
        {uploadFile && <AttachmentButton editor={editor} iconSize={20} />}
      </div>
      {inlineGroup("history", uploadFile && <Separator />)}
      {overflow.length > 0 && (
        <MoreFormattingOptions>
          {overflow.map((name) => (
            <React.Fragment key={name}>{groups[name]}</React.Fragment>
          ))}
        </MoreFormattingOptions>
      )}
    </div>
  );
}

function useToolbarOverflow(rowRef: React.RefObject<HTMLDivElement>) {
  const [count, setCount] = React.useState(0);

  React.useLayoutEffect(() => {
    const row = rowRef.current;
    if (!row) return;

    // Keep the last measured width for groups that are currently in More.
    const widths = new Map<string, number>();
    const measure = () => {
      const button = row.querySelector("button");
      if (!button || !row.clientWidth) return;

      // Layout widths stay unscaled when an embedded editor uses a CSS transform.
      row.querySelectorAll<HTMLElement>("[data-tool-group]").forEach((group) => {
        const name = group.dataset.toolGroup;
        if (name) widths.set(name, group.offsetWidth);
      });

      setCount(overflowCount(widths, row.clientWidth, button.offsetWidth));
    };

    measure();
    if (typeof ResizeObserver === "undefined") {
      window.addEventListener("resize", measure);
      return () => window.removeEventListener("resize", measure);
    }
    const observer = new ResizeObserver(measure);
    observer.observe(row);
    return () => observer.disconnect();
  }, [rowRef]);

  return overflowOrder.slice(0, count);
}

function overflowCount(widths: Map<string, number>, available: number, moreButtonWidth: number) {
  const fullWidth = Array.from(widths.values()).reduce((sum, width) => sum + width, 0);
  if (fullWidth <= available) return 0;

  let required = fullWidth + moreButtonWidth;
  for (const [index, name] of overflowOrder.entries()) {
    required -= widths.get(name) ?? 0;
    if (required <= available) return index + 1;
  }
  return overflowOrder.length;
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
