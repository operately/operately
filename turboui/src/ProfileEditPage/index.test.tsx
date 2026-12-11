import React from "react";
import { configure, fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import "@testing-library/jest-dom";
import "../i18n";

import { ProfileEditPage } from "./index";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

jest.mock("../RichEditor", () => ({
  Editor: () => <div />,
  useEditor: () => ({ editor: null, localDraftRestored: false }),
}));

configure({ testIdAttribute: "data-test-id" });

function renderPage(overrides: Partial<ProfileEditPage.Props> = {}) {
  const props: ProfileEditPage.Props = {
    person: { id: "person-1", fullName: "Ada Lovelace", avatarUrl: null, title: "Engineer" },
    fullName: "Ada Lovelace",
    title: "Engineer",
    aboutMe: null,
    manager: null,
    onFullNameChange: jest.fn(),
    onTitleChange: jest.fn(),
    onAboutMeChange: jest.fn(),
    onManagerChange: jest.fn(),
    onSubmit: jest.fn().mockResolvedValue(undefined),
    managerSearch: { people: [], onSearch: jest.fn().mockResolvedValue(undefined) },
    richTextHandlers: createMockRichEditorHandlers(),
    isCurrentUser: true,
    fromLocation: null,
    companyAdminPath: "/admin",
    managePeoplePath: "/admin/people",
    homePath: "/",
    ...overrides,
  };

  return render(
    <MemoryRouter>
      <ProfileEditPage {...props} />
    </MemoryRouter>,
  );
}

test.each([true, false])("keeps personal preferences out of profile editing (self: %s)", (isCurrentUser) => {
  renderPage({ isCurrentUser });
  expect(screen.getByTestId("name")).toBeInTheDocument();
  expect(screen.getByTestId("title")).toBeInTheDocument();
  expect(screen.getByTestId("manager")).toBeInTheDocument();
  for (const field of ["language", "timezone", "time-format"]) {
    expect(screen.queryByTestId(field)).not.toBeInTheDocument();
  }
});

test.each([true, false])("keeps contact management separate from the main form (self: %s)", (isCurrentUser) => {
  const onSubmit = jest.fn().mockResolvedValue(undefined);
  renderPage({ isCurrentUser, onSubmit, contactDetails: <div data-test-id="contact-details" /> });
  const saveButton = screen.getByTestId("submit");

  expect(saveButton).toHaveAttribute("form", screen.getByTestId("name").closest("form")?.id);
  fireEvent.click(saveButton);
  expect(onSubmit).toHaveBeenCalledTimes(1);

  const contactDetails = screen.queryByTestId("contact-details");
  if (isCurrentUser) {
    expect(contactDetails).toBeInTheDocument();
    expect(contactDetails?.closest("form")).toBeNull();
    expect(contactDetails?.compareDocumentPosition(saveButton)).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
  } else {
    expect(contactDetails).toBeNull();
  }
});
