import React from "react";
import { useTranslation } from "react-i18next";
import { Link, DimmedLink } from "../Link";
import { Trans } from "../Translate";
import { DateDisplay } from "../DateField";
import { IconGoalPlain } from "../icons";
import { formatValueAndUnit } from "../utils/goalTargetProgress";
import { KpiDate, useKpiFormatting } from "./formatting";
import type { Goal, Target } from "../ApiTypes";
import { fromIsoDate } from "./utils";

interface Props {
  goals: Goal[];
  goalPath: (id: string) => string;
}

type MeasuredTarget = Target & { id: string; baselinePeriod: string; from: number; to: number };

function isMeasuredTarget(target: Target): target is MeasuredTarget {
  return !!target.id && !!target.baselinePeriod && target.from != null && target.to != null;
}

export function MeasuredGoals({ goals, goalPath }: Props) {
  const { t } = useTranslation();

  if (goals.length === 0) {
    return (
      <section>
        <h2 className="font-bold">{t("Linked goals")}</h2>
        <p
          className="mt-3 rounded-lg border border-stroke-base px-4 py-3 text-sm text-content-dimmed"
          data-test-id="measured-goals-empty"
        >
          {t("No goals to show.")} {t("To link this KPI, open a goal you can edit and select Link KPI under Targets.")}
        </p>
      </section>
    );
  }

  const active = goals.filter((goal) => !goal.closedAt);
  const completed = goals.filter((goal) => goal.closedAt);

  return (
    <>
      {active.length > 0 && (
        <GoalList title={completed.length ? t("Active goals") : t("Linked goals")} goals={active} goalPath={goalPath} />
      )}
      {completed.length > 0 && <GoalList title={t("Completed goals")} goals={completed} goalPath={goalPath} />}
    </>
  );
}

function GoalList({ title, goals, goalPath }: Props & { title: string }) {
  const { t } = useTranslation();
  return (
    <section>
      <h2 className="font-bold">{title}</h2>
      <ul className="mt-3 space-y-2">
        {goals.map((goal) => {
          const targets = (goal.targets ?? []).filter(isMeasuredTarget);
          return (
            <li key={goal.id} className="space-y-2 rounded-lg border border-stroke-base px-4 py-3">
              {goal.parentGoal && (
                <div className="flex items-center gap-1.5 text-xs text-content-dimmed">
                  <IconGoalPlain size={14} />
                  <DimmedLink to={goalPath(goal.parentGoal.id)} underline="hover">
                    {t("Parent goal")} · {goal.parentGoal.name}
                  </DimmedLink>
                </div>
              )}
              <Link
                to={goalPath(goal.id)}
                className="block font-semibold"
                underline="hover"
                testId={`measured-goal-${goal.id}`}
              >
                {goal.name}
              </Link>
              {targets.map((target) => (
                <p key={target.id} className="text-sm text-content-dimmed">
                  {targets.length > 1 && <strong>{target.name} · </strong>}
                  <Measurement goal={goal} target={target} />
                </p>
              ))}
            </li>
          );
        })}
      </ul>
    </section>
  );
}

function Measurement({ goal, target }: { goal: Goal; target: MeasuredTarget }) {
  const { locale } = useKpiFormatting();
  const format = (value: number) => formatValueAndUnit(value, target.unit ?? "", locale);

  if (goal.closedAt) {
    const components = { date: <KpiDate time={new Date(goal.closedAt)} timestamp withYear /> };
    return target.value == null ? (
      <Trans i18nKey="Completed <date/> · Reading unavailable" components={components} />
    ) : (
      <Trans
        i18nKey="Completed <date/> at {{value}}"
        values={{ value: format(target.value) }}
        components={components}
      />
    );
  }

  const values = { baseline: format(target.from), target: format(target.to) };
  const baseline = <KpiDate time={fromIsoDate(target.baselinePeriod)} />;

  const dueDate = goal.timeframe?.contextualEndDate;
  return dueDate ? (
    <Trans
      i18nKey="Baseline {{baseline}} on <start/> · Target {{target}} by <end/>"
      values={values}
      components={{
        start: baseline,
        end:
          dueDate.dateType === "day" ? (
            <KpiDate time={fromIsoDate(dueDate.date)} withYear />
          ) : (
            <DateDisplay date={{ ...dueDate, date: fromIsoDate(dueDate.date) }} locale={locale} />
          ),
      }}
    />
  ) : (
    <Trans
      i18nKey="Baseline {{baseline}} on <start/> · Target {{target}}"
      values={values}
      components={{ start: baseline }}
    />
  );
}
