import React from "react";
import { useTranslation } from "react-i18next";
import { Trans } from "../Translate";
import { IconSquareCheckFilled } from "../icons";
import { ActivityAuthor, ActivityRow } from "../Timeline/ActivityRow";
import type { AcknowledgmentProps } from "../Timeline/types";

export {
  MilestoneCompletedActivity as MilestoneCompletedFeedRow,
  MilestoneReopenedActivity as MilestoneReopenedFeedRow,
} from "../Timeline/ActivityComponents";

export function AcknowledgmentFeedRow({
  person,
  ackAt,
  label,
  formattedTimePreferences,
}: AcknowledgmentProps & { label?: string }) {
  const { t } = useTranslation();
  return (
    <ActivityRow
      testId="timeline-acknowledgment"
      icon={<IconSquareCheckFilled size={16} className="text-accent-1" />}
      insertedAt={ackAt}
      formattedTimePreferences={formattedTimePreferences}
    >
      <Trans
        i18nKey="<author/> acknowledged this {{label}}"
        values={{ label: label ?? t("check-in") }}
        components={{ author: <ActivityAuthor person={person} /> }}
      />
    </ActivityRow>
  );
}
