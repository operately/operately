import React from "react";
import { useTranslation } from "react-i18next";
import type { TFunction } from "i18next";
import { DangerButton, PrimaryButton, SecondaryButton } from "../Button";
import { WarningCallout } from "../Callouts";
import { FormattedTime, FormattedTimePreferences } from "../FormattedTime";
import { Modal } from "../Modal";
import { StatusBadge } from "../StatusBadge";
import { TextField } from "../TextField";
import { formatNumber } from "../utils/formatting";

type Action = "none" | "throttled" | "restricted" | "suspended" | "pending_review" | "banned";
type Decision = "suspend" | "restore" | "confirm" | "dismiss";

interface IncidentEvent {
  id: string;
  kind: Decision | "high_volume" | "distinct_failures" | "admin_denied" | "internal_network_blocked";
  occurredAt: string;
  action: Action;
  expiresAt?: string | null;
  count?: number | null;
  actorEmail?: string | null;
  reason?: string | null;
}

interface Incident {
  id: string;
  status: "open" | "confirmed" | "dismissed";
  action: Action;
  manual: boolean;
  openedAt: string;
  expiresAt?: string | null;
  releasedAt?: string | null;
  events: IncidentEvent[];
}

interface Review {
  action: Decision;
  incidentId?: string;
  version: number;
}

interface ReviewDraft extends Review {
  reason: string;
}

interface Props {
  account: { fullName: string; email: string };
  canReview: boolean;
  formattedTimePreferences: FormattedTimePreferences;
  data?: { currentIncidentId?: string | null; incidents: Incident[]; version: number };
  loadFailed: boolean;
  reviewError?: string;
  onRetry: () => void;
  onClose: () => void;
  onReview: (input: ReviewDraft) => Promise<unknown>;
}

export function AccountRestrictionBadge({ action }: { action: Action }) {
  const { t } = useTranslation();
  const status =
    action === "none" ? "on_track" : action === "restricted" || action === "throttled" ? "caution" : "off_track";
  return (
    <StatusBadge
      status={status}
      customLabel={actionLabel(t, action)}
      testId={`account-status-${action}`}
      className="whitespace-normal"
    />
  );
}

export function AccountAccessDialog(props: Props) {
  const { t } = useTranslation();
  const { data, account, canReview, formattedTimePreferences: preferences } = props;
  const [pending, setPending] = React.useState<ReviewDraft | null>(null);
  const [saving, setSaving] = React.useState(false);
  const [failed, setFailed] = React.useState(false);
  const historyChanged = pending && data && !saving && pending.version !== data.version;

  function startReview(review: Review) {
    const sameDecision = pending && pending.action === review.action && pending.incidentId === review.incidentId;
    setPending({ ...review, reason: sameDecision ? pending.reason : "" });
    setFailed(false);
  }

  async function submit() {
    if (!pending || saving || historyChanged) return;
    setSaving(true);
    setFailed(false);
    try {
      await props.onReview({ ...pending, reason: pending.reason.trim() });
      setPending(null);
    } catch {
      setFailed(true);
    } finally {
      setSaving(false);
    }
  }

  return (
    <Modal
      isOpen
      trapFocus
      title={t("Review restrictions")}
      onClose={saving ? null : props.onClose}
      size="large"
      testId="account-access-dialog"
    >
      <div className="space-y-5 text-sm break-words">
        <div>
          <div className="font-semibold text-base">{account.fullName}</div>
          <div className="text-content-dimmed">{account.email}</div>
        </div>
        {historyChanged ? (
          <WarningCallout message={t("Account access changed. Review the latest history and try again.")} />
        ) : pending && failed ? (
          <WarningCallout
            testId="review-error"
            message={t("Could not update account access.")}
            description={props.reviewError}
          />
        ) : null}
        {pending && data && !historyChanged ? (
          <ReviewForm
            incident={data.incidents.find((incident) => incident.id === pending.incidentId)}
            preferences={preferences}
            review={pending}
            label={decisionLabel(t, pending.action, data.incidents)}
            saving={saving}
            onReasonChange={(reason) => setPending({ ...pending, reason })}
            onCancel={() => setPending(null)}
            onSubmit={submit}
          />
        ) : props.loadFailed ? (
          <div className="space-y-3">
            <WarningCallout message={t("Could not load account access.")} />
            <SecondaryButton onClick={props.onRetry} size="sm">
              {t("Retry")}
            </SecondaryButton>
          </div>
        ) : !data ? (
          <div>{t("Loading…")}</div>
        ) : (
          <AccessOverview data={data} canReview={canReview} preferences={preferences} onStart={startReview} />
        )}
      </div>
    </Modal>
  );
}

function AccessOverview({
  data,
  canReview,
  preferences,
  onStart,
}: {
  data: NonNullable<Props["data"]>;
  canReview: boolean;
  preferences: FormattedTimePreferences;
  onStart: (review: Review) => void;
}) {
  const { t } = useTranslation();
  const confirmLabel = decisionLabel(t, "confirm", data.incidents);
  const current = data.incidents.find((incident) => incident.id === data.currentIncidentId);
  function start(action: Decision, incidentId?: string) {
    onStart({ action, incidentId, version: data.version });
  }

  return (
    <>
      <div className="space-y-2 rounded-lg bg-surface-dimmed p-4">
        <div className="flex flex-wrap items-center gap-2">
          <span className="font-semibold">{t("Current access")}</span>
          <AccountRestrictionBadge action={current?.action ?? "none"} />
        </div>
        {current && <CurrentReason incident={current} />}
        {current?.expiresAt && (
          <div>
            {t("Expires")} <Timestamp time={current.expiresAt} preferences={preferences} />
          </div>
        )}
        {canReview && (
          <div className="flex flex-wrap gap-2 pt-1">
            {current && (
              <PrimaryButton size="sm" testId="restore-account" onClick={() => start("restore")}>
                {t("Restore access")}
              </PrimaryButton>
            )}
            {current?.action !== "banned" && current?.action !== "pending_review" && (
              <SecondaryButton size="sm" testId="suspend-account" onClick={() => start("suspend")}>
                {t("Suspend account")}
              </SecondaryButton>
            )}
          </div>
        )}
      </div>
      <div>
        <h3 className="font-semibold">{t("Incident history")}</h3>
        {data.incidents.length === 0 && <div className="mt-2 text-content-dimmed">{t("No incidents recorded.")}</div>}
        <div className="divide-y divide-stroke-base">
          {data.incidents.map((incident) => (
            <div key={incident.id} className="space-y-3 py-3" data-test-id={`incident-${incident.id}`}>
              {incident.events.map((event) => (
                <EventDetails key={event.id} event={event} preferences={preferences} />
              ))}
              {canReview && incident.status === "open" && !(incident.manual && incident.releasedAt) && (
                <div className="flex flex-wrap gap-2">
                  {!incident.manual && (
                    <SecondaryButton
                      size="xs"
                      testId={`confirm-${incident.id}`}
                      onClick={() => start("confirm", incident.id)}
                    >
                      {confirmLabel}
                    </SecondaryButton>
                  )}
                  <SecondaryButton
                    size="xs"
                    testId={`dismiss-${incident.id}`}
                    onClick={() => start("dismiss", incident.id)}
                  >
                    {t("Dismiss incident")}
                  </SecondaryButton>
                </div>
              )}
            </div>
          ))}
        </div>
      </div>
    </>
  );
}

function decisionLabel(t: TFunction, action: Decision, incidents: Incident[]) {
  const willBan = incidents.some((incident) => incident.status === "confirmed");
  return {
    suspend: t("Suspend account"),
    restore: t("Restore access"),
    dismiss: t("Dismiss incident"),
    confirm: willBan ? t("Confirm and ban account") : t("Confirm abuse"),
  }[action];
}

function CurrentReason({ incident }: { incident: Incident }) {
  const { t } = useTranslation();
  const reason = incident.events.find((e) => e.kind === (incident.action === "banned" ? "confirm" : "suspend"))?.reason;
  const signals = incident.events.filter((e) => e.count != null).map((e) => eventLabel(t, e.kind));
  return <div>{reason ?? Array.from(new Set(signals)).join(" · ")}</div>;
}

function EventDetails({ event, preferences }: { event: IncidentEvent; preferences: FormattedTimePreferences }) {
  const { t } = useTranslation();
  return (
    <div>
      <div className="flex flex-wrap justify-between gap-x-3">
        <span className="font-medium">
          {eventLabel(t, event.kind)}
          {event.count != null && ` × ${formatNumber(event.count, preferences.locale)}`}
        </span>
        <span className="text-xs text-content-dimmed">
          <Timestamp time={event.occurredAt} preferences={preferences} />
        </span>
      </div>
      {event.actorEmail && <div className="text-xs text-content-dimmed">{event.actorEmail}</div>}
      {event.reason && <div className="whitespace-pre-wrap">{event.reason}</div>}
      <div className="mt-1 text-xs text-content-dimmed">
        {actionLabel(t, event.action)}
        {event.expiresAt && (
          <>
            {" "}
            · {t("Expires")} <Timestamp time={event.expiresAt} preferences={preferences} />
          </>
        )}
      </div>
    </div>
  );
}

function Timestamp({ time, preferences }: { time: string; preferences: FormattedTimePreferences }) {
  return (
    <>
      <FormattedTime {...preferences} time={time} format="short-date" withYear />{" "}
      <FormattedTime {...preferences} time={time} format="time-only" />
    </>
  );
}

function ReviewForm({
  review,
  incident,
  preferences,
  label,
  saving,
  onReasonChange,
  onCancel,
  onSubmit,
}: {
  incident?: Incident;
  preferences: FormattedTimePreferences;
  review: ReviewDraft;
  label: string;
  saving: boolean;
  onReasonChange: (reason: string) => void;
  onCancel: () => void;
  onSubmit: () => void;
}) {
  const { t } = useTranslation();
  const message = {
    suspend: t(
      "This signs the user out of all companies and revokes their tokens. Access stays blocked until you restore it.",
    ),
    restore: t("This lifts all active restrictions. Revoked sessions and tokens stay invalid."),
    confirm: t("Confirming a second incident permanently bans this account."),
    dismiss: t("This lifts only the restrictions from this incident."),
  };
  const Submit = review.action === "suspend" || review.action === "confirm" ? DangerButton : PrimaryButton;

  return (
    <div className="space-y-4">
      <WarningCallout message={label} description={message[review.action]} />
      {incident && (
        <div>
          <CurrentReason incident={incident} />
          <Timestamp time={incident.openedAt} preferences={preferences} />
        </div>
      )}
      <TextField
        variant="form-field"
        testId="review-reason"
        label={t("Reason")}
        text={review.reason}
        onChange={onReasonChange}
        onChangeOnType
        autofocus
        readonly={saving}
      />
      <div className="flex justify-end gap-2">
        <SecondaryButton size="sm" disabled={saving} onClick={onCancel}>
          {t("Cancel")}
        </SecondaryButton>
        <Submit size="sm" testId="submit-review" loading={saving} disabled={!review.reason.trim()} onClick={onSubmit}>
          {label}
        </Submit>
      </div>
    </div>
  );
}

function actionLabel(t: TFunction, action: Action) {
  return {
    none: t("No restrictions"),
    throttled: t("Throttled"),
    restricted: t("Restricted"),
    suspended: t("Suspended"),
    pending_review: t("Suspended pending review"),
    banned: t("Banned"),
  }[action];
}

function eventLabel(t: TFunction, kind: IncidentEvent["kind"]) {
  return {
    high_volume: t("High request volume"),
    distinct_failures: t("Distinct failed requests"),
    admin_denied: t("Site admin access denied"),
    internal_network_blocked: t("Internal network access blocked"),
    suspend: t("Manual suspension"),
    confirm: t("Abuse confirmed"),
    dismiss: t("Incident dismissed"),
    restore: t("Access restored"),
  }[kind];
}
