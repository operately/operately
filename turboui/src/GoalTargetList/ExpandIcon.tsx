import React from "react";
import classNames from "classnames";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { IconChevronDown } from "../icons";

interface Props {
  expanded: boolean;
  label: string;
  className?: string;

  onClick: (e: React.MouseEvent) => void;
}

export function ExpandIcon({ expanded, label, onClick, className }: Props) {
  className = classNames(className, "mt-2 transition-all", { "rotate-180": expanded });

  return (
    <UnstyledButton ariaLabel={label} aria-expanded={expanded} onClick={onClick} className="self-start">
      <IconChevronDown size={14} className={className} />
    </UnstyledButton>
  );
}
