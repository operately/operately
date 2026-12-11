import React from "react";
import { useLocation } from "react-router";
import { ContactPolicyReminder } from "turboui";
import { contactDetailsAnchor, useContactPolicy } from "@/models/companies/contactPolicy";
import { ProfileContactDetailsSection } from "@/models/people/ProfileContactDetailsSection";

export function EditableContactDetails({ personId, canEdit }: { personId: string; canEdit: boolean }) {
  const section = React.useRef<HTMLDivElement>(null);
  const { hash } = useLocation();
  const { data } = useContactPolicy(canEdit);

  React.useEffect(() => {
    if (hash === `#${contactDetailsAnchor}`) section.current?.scrollIntoView();
  }, [hash]);

  return (
    <div ref={section} id={contactDetailsAnchor}>
      <ProfileContactDetailsSection
        personId={personId}
        canEdit={canEdit}
        notice={
          canEdit && data?.missingTypes.length ? <ContactPolicyReminder missingTypes={data.missingTypes} /> : undefined
        }
      />
    </div>
  );
}
