import React from "react";
import "@testing-library/jest-dom";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { showSuccessToast } from "../Toasts";
import { ProfileContactDetails } from "../ProfileContactDetails";
import { ProfilePage } from ".";
import { i18n, setupTestCatalog } from "../../test/i18n";
import { defaultFormattedTimePreferences } from "../utils/storybook/formattedTime";
import { mockTasksTabItems, mockTaskStatusOptions } from "../WorkMap/tests/mockData";

jest.mock("../Toasts", () => ({ ...jest.requireActual("../Toasts"), showSuccessToast: jest.fn() }));

setupTestCatalog();
beforeAll(() => {
  Element.prototype.scrollIntoView = jest.fn();
});
const person = {
  id: "person",
  fullName: "Ana <resource>",
  title: "Designer",
  email: "ana@example.com",
  avatarUrl: null,
  profileLink: "/people/person",
};
const props: ProfilePage.Props = {
  person,
  title: "Profile",
  manager: { ...person, id: "manager", fullName: "Manager name", profileLink: "/people/manager" },
  peers: Array.from({ length: 5 }, (_, i) => ({
    ...person,
    id: `peer-${i}`,
    fullName: `Peer ${i}`,
    profileLink: `/people/peer-${i}`,
  })),
  reports: [{ ...person, id: "report", fullName: "Report name", profileLink: "/people/report" }],
  workMap: [],
  reviewerWorkMap: [],
  taskOrdering: [],
  onTaskOrderingChange: async () => {},
  taskOrderingSaving: false,
  activityFeed: <div data-testid="feed" />,
  editProfilePath: "/edit",
  canEditProfile: true,
  viewer: person,
  aboutMe: JSON.stringify({
    type: "doc",
    content: [{ type: "paragraph", content: [{ type: "text", text: "Literal biography" }] }],
  }),
  contactDetails: (
    <ProfileContactDetails
      methods={[
        {
          __typename: "contact_method",
          id: "contact",
          type: "email",
          label: "Example contact",
          value: "contact@example.com",
          preferred: false,
        },
      ]}
    />
  ),
  mentionedPersonLookup: async () => null,
  taskList: { canEdit: false },
  formattedTimePreferences: defaultFormattedTimePreferences,
};

test.each(["en", "pt-BR"])("profile tabs and colleague controls translate in %s", async (language) => {
  await i18n.changeLanguage(language);
  render(
    <MemoryRouter>
      <ProfilePage {...props} />
    </MemoryRouter>,
  );
  expect(screen.getByText(i18n.t("Assigned tasks will appear here."), { exact: false })).toBeVisible();
  expect(screen.getByRole("link", { name: i18n.t("Edit Profile") })).toHaveAttribute("href", "/edit");
  fireEvent.click(screen.getByText(i18n.t("About")));
  for (const key of ["About me", "Contact details", "Colleagues", "Manager", "Peers"])
    expect(screen.getByText(i18n.t(key))).toBeVisible();
  expect(screen.getByText(i18n.t("Reports", { context: "people" }))).toBeVisible();
  expect(screen.getByText("Literal biography")).toBeVisible();
  expect(screen.getByRole("link", { name: "contact@example.com" })).toHaveAttribute(
    "href",
    "mailto:contact@example.com",
  );
  expect(screen.queryByText(person.email)).not.toBeInTheDocument();
  expect(screen.queryByRole("link", { name: /Peer 4/ })).toBeNull();
  fireEvent.click(screen.getByRole("button", { name: i18n.t("Show all") }));
  expect(screen.getByRole("link", { name: /Peer 4/ })).toHaveAttribute("href", "/people/peer-4?tab=about");
  fireEvent.click(screen.getByText(i18n.t("Activity")));
  expect(screen.getByText(i18n.t("Recent activity"))).toBeVisible();
  expect(screen.getByTestId("feed")).toBeInTheDocument();
});

test("profile copy uses substituted translations", () => {
  i18n.addResourceBundle(
    "en",
    "translation",
    {
      "Assigned tasks will appear here.": "Translated empty state",
      About: "Translated about",
      "Contact details": "Translated contact",
    },
    true,
    true,
  );
  render(
    <MemoryRouter>
      <ProfilePage {...props} />
    </MemoryRouter>,
  );
  expect(screen.getByText("Translated empty state", { exact: false })).toBeVisible();
  fireEvent.click(screen.getByText("Translated about"));
  expect(screen.getByText("Translated contact")).toBeVisible();
});

test.each(["self", "other", "saving"])("task reorder controls respect %s state", (state) => {
  const { container } = render(
    <MemoryRouter>
      <ProfilePage
        {...props}
        workMap={mockTasksTabItems}
        viewer={state === "other" ? { ...person, id: "other" } : person}
        onTaskOrderingChange={jest.fn()}
        taskOrderingSaving={state === "saving"}
      />
    </MemoryRouter>,
  );
  expect(container.querySelector('[draggable="true"]') !== null).toBe(state === "self");
  if (state === "self") {
    fireEvent.click(screen.getByText(i18n.t("Assigned")));
    expect(container.querySelector('[draggable="true"]')).toBeNull();
  }
});

test("task names share a cell with a link to their project or parent space", () => {
  const [baseTask] = mockTasksTabItems;
  if (!baseTask) throw new Error("Missing task fixture");
  const projectTask = { ...baseTask, name: "Review proposal", projectPath: "/projects/onboarding" };
  const spaceTask = {
    ...baseTask,
    id: "space-task",
    name: "Book offsite",
    project: null,
    projectPath: null,
    spacePath: "/spaces/product",
  };
  render(
    <MemoryRouter>
      <ProfilePage {...props} workMap={[projectTask, spaceTask]} />
    </MemoryRouter>,
  );

  expect(screen.getAllByRole("columnheader").map((header) => header.textContent)).toEqual(
    ["Name", "Due date", "Status", "Assigned On"].map((label) => i18n.t(label)),
  );
  const projectCell = within(screen.getByRole("cell", { name: /Review proposal/ }));
  expect(projectCell.getByRole("link", { name: "Improve onboarding" })).toHaveAttribute("href", "/projects/onboarding");
  const spaceCell = within(screen.getByRole("cell", { name: /Book offsite/ }));
  expect(spaceCell.getByRole("link", { name: "Product" })).toHaveAttribute("href", "/spaces/product");
});

test("mobile and desktop use the same calendar date format when the browser region differs from the app language", () => {
  const [baseTask] = mockTasksTabItems;
  if (!baseTask) throw new Error("Missing task fixture");
  const endDate = { date: new Date(2040, 11, 31), value: "Dec 31, 2040", dateType: "day" as const };
  const task = { ...baseTask, timeframe: { startDate: null, endDate } };
  render(
    <MemoryRouter>
      <ProfilePage
        {...props}
        workMap={[task]}
        formattedTimePreferences={{ ...defaultFormattedTimePreferences, locale: "en-GB" }}
      />
    </MemoryRouter>,
  );
  const titleCell = screen.getByRole("cell", { name: new RegExp(task.name) });
  const desktopDate = screen.getByRole("button", { name: /2040/ });
  expect(desktopDate).toHaveTextContent("Dec 31, 2040");
  expect(titleCell).toHaveTextContent("Dec 31, 2040");
});

test("wires status editing in the Tasks tab and updates the count when refetched tasks change", async () => {
  const [baseTask] = mockTasksTabItems;
  const closedStatus = mockTaskStatusOptions.find((status) => status.closed);
  if (!baseTask || !closedStatus) throw new Error("Missing task fixture");
  const task = { ...baseTask, canEditTask: true, taskStatuses: [...mockTaskStatusOptions] };
  const save = jest.fn().mockResolvedValue(undefined);
  const page = (tasks: (typeof task)[]) => (
    <MemoryRouter>
      <ProfilePage {...props} workMap={tasks} onTaskStatusChange={save} />
    </MemoryRouter>
  );
  const { container, rerender } = render(page([task]));
  expect(container.querySelector('[data-test-id="tab-tasks"]')).toHaveTextContent("1");
  fireEvent.click(screen.getByRole("button", { name: task.taskStatus?.label }));
  fireEvent.click(screen.getByText(closedStatus.label));
  await waitFor(() => expect(save).toHaveBeenCalledWith(expect.objectContaining({ id: task.id }), closedStatus));

  rerender(page([]));
  expect(screen.queryByRole("table")).not.toBeInTheDocument();
  expect(container.querySelector('[data-test-id="tab-tasks"]')).not.toHaveTextContent("1");
});

test("one-click completion can be undone after the task leaves My Work", async () => {
  const [baseTask] = mockTasksTabItems;
  const [, inProgress, done, canceled] = mockTaskStatusOptions;
  if (!baseTask) throw new Error("Missing task fixture");
  const task = {
    ...baseTask,
    canEditTask: true,
    taskStatus: { ...inProgress, id: "old-default-id" },
    taskStatuses: [canceled, done, inProgress],
  };
  const save = jest.fn().mockResolvedValue(undefined);
  const page = (tasks: (typeof task)[]) => (
    <MemoryRouter>
      <ProfilePage {...props} workMap={tasks} onTaskStatusChange={save} />
    </MemoryRouter>
  );
  const { rerender } = render(page([task]));
  fireEvent.click(screen.getByRole("checkbox", { name: new RegExp(task.name) }));
  await waitFor(() => expect(showSuccessToast).toHaveBeenCalled());
  expect(save).toHaveBeenCalledWith(expect.objectContaining({ id: task.id }), done);
  rerender(page([]));
  const options = jest.mocked(showSuccessToast).mock.lastCall?.[2];
  expect(options?.action?.label).toBe(i18n.t("Undo"));
  await options?.action?.onClick();
  expect(save).toHaveBeenLastCalledWith(expect.objectContaining({ id: task.id }), inProgress);
});
