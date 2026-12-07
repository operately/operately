import { useTranslation } from "react-i18next";
import * as React from "react";
import * as Pages from "@/components/Pages";
import * as Paper from "@/components/PaperContainer";
import { PageNavigation } from "turboui";

import { Form } from "@/features/ProjectRetrospective";
import { useLoadedData } from "./loader";
import { usePaths } from "@/routes/paths";
import { buildProjectRetrospectiveEditNavigation } from "../ProjectRetrospectivePage/navigation";

export function Page() {
  const { t } = useTranslation();
  const { retrospective, project } = useLoadedData();
  const paths = usePaths();

  return (
    <Pages.Page title={t("Editing Retrospective")}>
      <Paper.Root>
        <PageNavigation
          items={buildProjectRetrospectiveEditNavigation(project, paths)}
          testId="project-retrospective-navigation"
        />
        <Paper.Body minHeight="none">
          <div className="text-content-accent text-3xl font-extrabold mb-8">{t("Editing Project Retrospective")}</div>

          <Form mode="edit" project={retrospective.project} retrospective={retrospective} />
        </Paper.Body>
      </Paper.Root>
    </Pages.Page>
  );
}
