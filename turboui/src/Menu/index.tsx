import { useEmbedding, portalPosition } from "../Embedding";
import * as DropdownMenu from "../Embedding/DropdownMenu";
import * as React from "react";
import { createPortal } from "react-dom";
import { useNavigate } from "react-router";
import { DivLink } from "../Link";
import { IconCheck, IconChevronDown, IconChevronRight, IconDots } from "../icons";

import { TestableElement, createTestId } from "../TestableElement";
import classNames from "../utils/classnames";
import { useWindowSizeBreakpoints } from "../utils/useWindowSizeBreakpoint";

type Size = "tiny" | "small" | "medium" | "large" | "xlarge" | "xxlarge" | "xxxlarge";

interface MenuProps extends TestableElement {
  triggerIcon?: React.ComponentType<{ size: number }>;
  triggerLabel?: string;
  showTriggerChevron?: boolean;
  triggerClassName?: string;
  triggerRef?: React.Ref<HTMLButtonElement>;
  ariaLabel?: string;
  children: React.ReactNode;
  customTrigger?: React.ReactNode;
  headerContent?: React.ReactNode;
  size?: Size;
  onOpenChange?: (open: boolean) => void;
  open?: boolean;
  anchorPosition?: { x: number; y: number };
  contentProps?: Omit<DropdownMenu.DropdownMenuContentProps, "children">;
  onCloseAutoFocus?: DropdownMenu.DropdownMenuContentProps["onCloseAutoFocus"];
  showArrow?: boolean;
  align?: "start" | "center" | "end";
  readonly?: boolean;
}

interface MenuItemProps extends TestableElement {
  children: React.ReactNode;
  icon?: React.ComponentType<{ size: any }>;
  className?: string;
  danger?: boolean;
  hidden?: boolean;
}

interface MenuLinkItemProps extends MenuItemProps {
  to: string;
  target?: string;
}

interface MenuActionItemProps extends MenuItemProps {
  onPointerEnter?: React.PointerEventHandler<HTMLDivElement>;
  onPointerLeave?: React.PointerEventHandler<HTMLDivElement>;
  onFocus?: React.FocusEventHandler<HTMLDivElement>;
  onBlur?: React.FocusEventHandler<HTMLDivElement>;
  onClick: () => void;
  keepOpen?: boolean;
  disabled?: boolean;
}

interface SubMenuProps {
  label: string;
  valueLabel?: React.ReactNode;
  icon?: React.ComponentType<{ size: any }>;
  children: React.ReactNode;
  hidden?: boolean;
}

export function Menu(props: MenuProps) {
  const hasVisibleChildren = useHasVisibleChildren(props.children);

  if (!hasVisibleChildren && !props.readonly) {
    return null;
  }

  return (
    <DropdownMenu.Root onOpenChange={props.onOpenChange} modal={false} open={props.readonly ? false : props.open}>
      <Trigger {...props} />

      {!props.readonly && (
        <DropdownMenu.Portal>
          <DropdownMenu.Content
            {...props.contentProps}
            className={classNames(menuContentClass, props.contentProps?.className)}
            style={menuContentStyle(props.size)}
            align={props.align}
            onCloseAutoFocus={props.onCloseAutoFocus}
          >
            {props.showArrow && <DropdownMenu.Arrow className="fill-surface-base" />}
            {props.headerContent && (
              <div className="px-3 py-2 border-b border-surface-outline">{props.headerContent}</div>
            )}
            {props.children}
          </DropdownMenu.Content>
        </DropdownMenu.Portal>
      )}
    </DropdownMenu.Root>
  );
}

function Trigger(props: MenuProps) {
  const embedding = useEmbedding();
  const TriggerIcon = props.triggerIcon ?? IconDots;
  if (props.anchorPosition) {
    // A noninteractive anchor positions a controlled menu at a context-click location.
    const trigger = (
      <DropdownMenu.Trigger asChild>
        <span
          aria-hidden="true"
          tabIndex={-1}
          style={{
            ...portalPosition(
              { left: props.anchorPosition.x, top: props.anchorPosition.y },
              embedding?.portalContainer,
            ),
            width: 1,
            height: 1,
            pointerEvents: "none",
          }}
        />
      </DropdownMenu.Trigger>
    );
    return embedding ? createPortal(trigger, embedding.portalContainer) : trigger;
  }
  if (props.customTrigger) {
    return (
      <DropdownMenu.Trigger
        asChild
        data-test-id={props.testId}
        disabled={props.readonly}
        aria-readonly={props.readonly || undefined}
      >
        {props.customTrigger}
      </DropdownMenu.Trigger>
    );
  } else {
    return (
      <DropdownMenu.Trigger
        ref={props.triggerRef}
        className={classNames(
          menuTriggerClass,
          props.triggerLabel && "flex items-center gap-2 text-sm font-medium",
          props.triggerClassName,
        )}
        aria-label={props.ariaLabel}
        data-test-id={props.testId}
        disabled={props.readonly}
        aria-readonly={props.readonly || undefined}
      >
        {props.triggerLabel ? (
          <>
            {props.triggerIcon && <TriggerIcon size={14} />}
            {props.triggerLabel}
            {(!props.triggerIcon || props.showTriggerChevron) && <IconChevronDown size={props.triggerIcon ? 12 : 16} />}
          </>
        ) : (
          <TriggerIcon size={20} />
        )}
      </DropdownMenu.Trigger>
    );
  }
}

export function SubMenu({ label, valueLabel, icon, children, hidden }: SubMenuProps) {
  const isXsScreen = useWindowSizeBreakpoints() === "xs";

  if (hidden) return null;

  return (
    <DropdownMenu.Sub>
      <DropdownMenu.SubTrigger asChild>
        <div className={menuItemClass} data-test-id={createTestId(label)}>
          <MenuItemIconAndTitle icon={icon}>{label}</MenuItemIconAndTitle>
          {valueLabel && <span className="text-content-subtle">{valueLabel}</span>}
          <IconChevronRight size={16} />
        </div>
      </DropdownMenu.SubTrigger>

      <DropdownMenu.Portal>
        {isXsScreen ? (
          <DropdownMenu.Content
            className={menuContentClass}
            sideOffset={6}
            align="start"
            alignOffset={-75}
            style={menuContentStyle()}
          >
            {children}
          </DropdownMenu.Content>
        ) : (
          <DropdownMenu.SubContent className={menuContentClass} style={menuContentStyle()}>
            {children}
          </DropdownMenu.SubContent>
        )}
      </DropdownMenu.Portal>
    </DropdownMenu.Sub>
  );
}

export function MenuLinkItem(props: MenuLinkItemProps) {
  const navigate = useNavigate();

  if (props.hidden) return null;

  if (props.target) {
    return (
      <DropdownMenu.Item asChild className={menuItemClassNames(props)}>
        <DivLink to={props.to} target={props.target} testId={props.testId}>
          <MenuItemIconAndTitle icon={props.icon}>{props.children}</MenuItemIconAndTitle>
        </DivLink>
      </DropdownMenu.Item>
    );
  }

  const handleClick = () => {
    navigate(props.to);
  };

  return (
    <DropdownMenu.Item className={menuItemClassNames(props)} data-test-id={props.testId} onSelect={handleClick}>
      <MenuItemIconAndTitle icon={props.icon}>{props.children}</MenuItemIconAndTitle>
    </DropdownMenu.Item>
  );
}

export function MenuActionItem(props: MenuActionItemProps) {
  if (props.hidden) return null;

  return (
    <DropdownMenu.Item
      className={menuItemClassNames(props)}
      disabled={props.disabled}
      onPointerEnter={props.onPointerEnter}
      onPointerLeave={props.onPointerLeave}
      onFocus={props.onFocus}
      onBlur={props.onBlur}
      data-test-id={props.testId}
      onSelect={(event) => {
        if (props.keepOpen) event.preventDefault();
        props.onClick();
      }}
    >
      <MenuItemIconAndTitle icon={props.icon}>{props.children}</MenuItemIconAndTitle>
    </DropdownMenu.Item>
  );
}

export function MenuSeparator() {
  return <DropdownMenu.Separator className="my-2 h-px bg-surface-outline" />;
}

export function MenuRadioItem({
  value,
  children,
  testId,
}: React.PropsWithChildren<TestableElement & { value: string }>) {
  return (
    <DropdownMenu.RadioItem value={value} className={menuItemClass} data-test-id={testId}>
      <span className="flex-1">{children}</span>
      <DropdownMenu.ItemIndicator>
        <IconCheck size={16} aria-hidden />
      </DropdownMenu.ItemIndicator>
    </DropdownMenu.RadioItem>
  );
}

function useHasVisibleChildren(children: React.ReactNode): boolean {
  return React.useMemo(() => {
    let hasVisible = false;
    React.Children.forEach(children, (child) => {
      if (React.isValidElement(child) && child.props.hidden !== true) {
        hasVisible = true;
      }
    });
    return hasVisible;
  }, [children]);
}

//
// Helpers
//

function menuContentStyle(size?: Size) {
  let width = "16rem";

  if (size === "tiny") width = "12rem";
  if (size === "small") width = "16rem";
  if (size === "medium") width = "20rem";
  if (size === "large") width = "24rem";
  if (size === "xlarge") width = "28rem";
  if (size === "xxlarge") width = "32rem";
  if (size === "xxxlarge") width = "40rem";

  return { minWidth: width };
}

const menuContentClass = classNames(
  "relative rounded-md mt-1 z-[100]",
  "py-2 shadow-lg ring-1 transition ring-surface-outline",
  "focus:outline-none",
  "bg-surface-base",
  "animateMenuSlideDown",
  "max-h-[var(--radix-dropdown-menu-content-available-height)] overflow-y-auto",
);

const menuTriggerClass = classNames(
  "block p-1.5 text-content-dimmed hover:text-content-base hover:bg-surface-dimmed rounded-full data-[state=open]:bg-surface-dimmed",
);

const menuItemClass = classNames(
  "cursor-pointer",
  "flex items-center gap-3",
  "block px-3 py-1 text-sm leading-6",
  "text-content-dimmed hover:bg-surface-highlight",
  "min-w-[150px]",
  "font-medium",
  "outline-none data-[highlighted]:bg-surface-highlight data-[disabled]:opacity-50 data-[disabled]:pointer-events-none",
);

function MenuItemIconAndTitle({ icon, children }: any) {
  return (
    <>
      {icon && <div className="shrink-0">{React.createElement(icon, { size: 20 })}</div>}
      <div className="break-keep flex-1">{children}</div>
    </>
  );
}

function menuItemClassNames(props: MenuItemProps) {
  return classNames(menuItemClass, props.className, {
    "hover:text-content-base": !props.danger,
    "hover:text-content-error": props.danger,
  });
}
