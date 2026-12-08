import React from "react";
import classNames from "classnames";
import { KpiReadingSource } from "turboui";
import { usePaths } from "@/routes/paths";

import { isKpiTarget, Target } from "./types";
import { ExpandIcon, TargetDetails, TargetNameSection, TargetValue } from "./components";

interface Props {
  index: number;
  target: Target;
  readonly?: boolean;
  editValue?: boolean;
}

export function DefaultTargetCard(props: Props) {
  const paths = usePaths();
  const [open, setOpen] = React.useState(false);
  const { index, target, readonly } = props;

  const measured = isKpiTarget(target);
  const readonlyValue = Boolean(readonly || !props.editValue || measured);
  const containerClass = classNames("max-w-full py-2 px-px border-t last:border-b border-stroke-base");

  const handleToggle = () => {
    setOpen(!open);
  };

  const handlePropagation = (e: React.MouseEvent<HTMLDivElement, MouseEvent>) => {
    if (!readonly) {
      e.stopPropagation();
    }
  };

  return (
    <div className={containerClass}>
      <div onClick={handleToggle} className="grid grid-cols-[1fr_auto_14px] gap-2 items-start cursor-pointer">
        <TargetNameSection target={target} truncate={!open} />
        <div onClick={handlePropagation}>
          <TargetValue readonly={readonlyValue} index={index} target={target} />
        </div>
        <ExpandIcon expanded={open} />
      </div>
      {measured && (
        <div className="ml-6">
          <KpiReadingSource
            source={
              target.kpiId && target.kpiSpaceId && target.kpiName
                ? { href: paths.spaceKpiPath(target.kpiSpaceId, target.kpiId), name: target.kpiName }
                : undefined
            }
          />
        </div>
      )}
      {open && <TargetDetails target={target} />}
    </div>
  );
}
