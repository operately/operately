import React from "react";
import { useTranslation } from "react-i18next";
import { Avatar, type AvatarPerson } from "../Avatar";

type Member = AvatarPerson & { id: string; fullName: string; missingLabels: string[] };

export function PolicyMemberGroups({
  members,
  missingTitle,
  completeTitle,
  testId,
}: {
  members: Member[];
  missingTitle: string;
  completeTitle: string;
  testId: string;
}) {
  return (
    <div className="mt-8 space-y-6" data-test-id={`${testId}-member-list`}>
      <MemberGroup
        title={missingTitle}
        members={members.filter((member) => member.missingLabels.length > 0)}
        testId={`${testId}-members-missing`}
      />
      <MemberGroup
        title={completeTitle}
        members={members.filter((member) => member.missingLabels.length === 0)}
        testId={`${testId}-members-complete`}
      />
    </div>
  );
}

function MemberGroup({ title, members, testId }: { title: string; members: Member[]; testId: string }) {
  const { t, i18n } = useTranslation();
  const list = new Intl.ListFormat(i18n.resolvedLanguage);
  const count = new Intl.NumberFormat(i18n.resolvedLanguage).format(members.length);

  return (
    <div data-test-id={testId}>
      <h3 className="mb-2 flex items-baseline gap-2 text-sm font-semibold">
        {title} <span className="font-normal tabular-nums text-content-dimmed">{count}</span>
      </h3>
      {members.length > 0 ? (
        <ul className="divide-y divide-stroke-base rounded-lg border border-stroke-base">
          {members.map((member) => (
            <li key={member.id} className="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2 text-sm">
              <Avatar person={member} size="small" />
              <span className="min-w-0 flex-1 break-words font-medium">{member.fullName}</span>
              {member.missingLabels.length > 0 && (
                <span className="text-content-dimmed">{list.format(member.missingLabels)}</span>
              )}
            </li>
          ))}
        </ul>
      ) : (
        <p className="text-sm text-content-dimmed">{t("None")}</p>
      )}
    </div>
  );
}
