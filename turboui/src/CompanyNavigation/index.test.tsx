import "@testing-library/jest-dom";
import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { createInstance } from "i18next";
import React from "react";
import { I18nextProvider } from "react-i18next";
import { MemoryRouter } from "react-router";

import { CompanyNavigation } from "./index";
import { defaultProps } from "./mockData";

function renderNav(overrides: Partial<CompanyNavigation.Props> = {}) {
  return render(
    <MemoryRouter>
      <CompanyNavigation {...defaultProps} {...overrides} />
    </MemoryRouter>,
  );
}

function getByTestId(testId: string): HTMLElement {
  const element = document.querySelector(`[data-test-id="${testId}"]`);

  if (!element) {
    throw new Error(`Unable to find element with data-test-id="${testId}"`);
  }

  return element as HTMLElement;
}

describe("CompanyNavigation", () => {
  it.each([
    { workMapV2Enabled: false, label: "Company" },
    { workMapV2Enabled: true, label: "Work Map" },
  ])("shows the $label link for the company map", ({ workMapV2Enabled, label }) => {
    renderNav({ workMapV2Enabled });

    const link = getByTestId("company-work-map-link");
    expect(link).toHaveAccessibleName(label);
    expect(link).toHaveAttribute("href", defaultProps.links.workMap);
  });

  it("shows review and notification counts", () => {
    renderNav();

    expect(getByTestId("review-link-count")).toHaveTextContent("2");
    expect(getByTestId("unread-notifications-count")).toHaveTextContent("3");
  });

  it("hides counts when they are zero", () => {
    renderNav({ unreadNotificationCount: 0, reviewCount: 0 });

    expect(document.querySelector(`[data-test-id="review-link-count"]`)).not.toBeInTheDocument();
    expect(document.querySelector(`[data-test-id="unread-notifications-count"]`)).not.toBeInTheDocument();
  });

  it("hides gated new-dropdown items when permissions are off", () => {
    renderNav({
      canAddGoal: false,
      canAddProject: false,
      canAddSpace: false,
      canInvitePeople: false,
    });

    expect(document.querySelector(`[data-test-id="new-dropdown"]`)).not.toBeInTheDocument();
  });

  it.each(["{Enter}", " "])("operates the Account menu with the keyboard using %s", async (key) => {
    const user = userEvent.setup();
    renderNav();

    const trigger = screen.getByRole("button", { name: "Account" });
    await user.tab({ shift: true });
    expect(trigger).toHaveFocus();
    expect(trigger).toHaveAttribute("aria-expanded", "false");

    await user.keyboard(key);
    expect(screen.getByRole("menu")).toBeInTheDocument();
    expect(trigger).toHaveAttribute("aria-expanded", "true");
    expect(getByTestId("profile-link")).toHaveFocus();

    await user.keyboard("{ArrowDown}");
    expect(getByTestId("settings-link")).toHaveFocus();

    await user.keyboard("{Escape}");
    await waitFor(() => expect(trigger).toHaveFocus());
    expect(screen.queryByRole("menu")).not.toBeInTheDocument();
    expect(trigger).toHaveAttribute("aria-expanded", "false");
  });

  it("switches to the selected saved identity when both accounts have the same name", async () => {
    const user = userEvent.setup();
    const onSwitch = jest.fn();
    renderNav({
      me: { ...defaultProps.me, avatarUrl: "/current-company-photo.png" },
      desktopAccounts: {
        accounts: [
          { id: "first", fullName: "Maya Lin", email: "maya@northline.example", avatarUrl: "/saved-photo.png" },
          { id: "second", fullName: "Maya Lin", email: "maya@fieldwork.example" },
          { id: "third", fullName: "Maya Lin", email: "maya@example.com", avatarUrl: null },
        ],
        currentAccountId: "second",
        onAdd: jest.fn(),
        onSwitch,
        onOpenChooser: jest.fn(),
      },
    });
    await user.click(getByTestId("account-menu"));
    expect(within(getByTestId("desktop-account-first")).getByRole("img")).toHaveAttribute("src", "/saved-photo.png");
    expect(within(getByTestId("desktop-account-second")).getByRole("img")).toHaveAttribute(
      "src",
      "/current-company-photo.png",
    );
    expect(within(getByTestId("desktop-account-third")).getByText("ML")).toBeInTheDocument();
    expect(getByTestId("desktop-account-second")).toHaveAttribute("aria-disabled", "true");
    await user.click(getByTestId("desktop-account-first"));
    expect(onSwitch).toHaveBeenCalledWith("first");
  });

  it("calls onLogOut from the account menu with pointer interaction", async () => {
    const user = userEvent.setup();
    const onLogOut = jest.fn();
    renderNav({ onLogOut });

    await user.click(screen.getByRole("button", { name: "Account" }));

    await waitFor(() => {
      expect(getByTestId("log-out-button")).toBeInTheDocument();
    });

    await user.click(getByTestId("log-out-button"));

    expect(onLogOut).toHaveBeenCalled();
  });

  it("truncates long company names in the dropdown trigger", () => {
    renderNav({ companyName: "Nexus Global Manufacturing Group" });

    const trigger = getByTestId("company-dropdown");

    expect(trigger).toHaveTextContent("Nexus Global Manufactur…");
    expect(trigger).toHaveAttribute("title", "Nexus Global Manufacturing Group");
  });

  it.each([
    { companyCount: 1, label: "Create Company", href: "/new" },
    { companyCount: 2, label: "Switch Company", href: "/lobby" },
    { companyCount: undefined, label: "Switch Company", href: "/lobby" },
  ])("uses the company menu to $label when companyCount is $companyCount", async ({ companyCount, label, href }) => {
    const user = userEvent.setup();
    renderNav({ companyCount });

    await user.click(getByTestId("company-dropdown"));

    expect(screen.getByRole("link", { name: label })).toHaveAttribute("href", href);
  });

  it("shows the instance admin link to site administrators", async () => {
    const user = userEvent.setup();
    renderNav({ isSiteAdmin: true });

    await user.click(getByTestId("company-dropdown"));

    expect(screen.getByRole("link", { name: "Saas Admin Panel" })).toHaveAttribute("href", "/admin");
  });

  it("hides the instance admin link from other users", async () => {
    const user = userEvent.setup();
    renderNav({ isSiteAdmin: false });

    await user.click(getByTestId("company-dropdown"));

    expect(screen.queryByRole("link", { name: "Saas Admin Panel" })).not.toBeInTheDocument();
  });

  it("keeps company and instance administration available on mobile while the company count loads", async () => {
    const originalWidth = window.innerWidth;
    Object.defineProperty(window, "innerWidth", { configurable: true, value: 500 });
    const user = userEvent.setup();
    const view = renderNav({ companyCount: undefined, isSiteAdmin: true });

    try {
      await user.click(screen.getByRole("button", { name: "Navigation menu" }));

      expect(screen.getByRole("link", { name: "Switch Company" })).toHaveAttribute("href", "/lobby");
      expect(screen.getByRole("link", { name: "Saas Admin Panel" })).toHaveAttribute("href", "/admin");
    } finally {
      view.unmount();
      Object.defineProperty(window, "innerWidth", { configurable: true, value: originalWidth });
    }
  });

  it("opens the desktop app and changes the preference from the narrow navigation menu", async () => {
    const originalWidth = window.innerWidth;
    Object.defineProperty(window, "innerWidth", { configurable: true, value: 500 });
    const user = userEvent.setup();
    const onOpen = jest.fn();
    const onTogglePreference = jest.fn();
    const view = renderNav({ browserDesktopLinks: { alwaysOpen: true, onOpen, onTogglePreference } });

    try {
      const navigationMenu = screen.getByRole("button", { name: "Navigation menu" });
      await user.click(navigationMenu);
      await user.click(getByTestId("open-in-desktop"));
      expect(onOpen).toHaveBeenCalledTimes(1);

      await user.click(navigationMenu);
      await user.click(getByTestId("desktop-link-preference"));
      expect(onTogglePreference).toHaveBeenCalledTimes(1);
    } finally {
      view.unmount();
      Object.defineProperty(window, "innerWidth", { configurable: true, value: originalWidth });
    }
  });

  it("does not show the update badge when it is disabled", () => {
    renderNav({ availableUpdate: { version: "v1.8" } });

    expect(document.querySelector(`[data-test-id="update-available-badge"]`)).not.toBeInTheDocument();
  });

  it("hides the update badge when enabled but no update is available", () => {
    renderNav({ showCurrentVersion: true });

    expect(document.querySelector(`[data-test-id="update-available-badge"]`)).not.toBeInTheDocument();
  });

  it("clearly identifies the available update and its version", () => {
    renderNav({ showCurrentVersion: true, availableUpdate: { version: "v1.8" } });

    const badge = getByTestId("update-available-badge");

    expect(badge).toHaveTextContent("v1.8 available");
    expect(badge).toHaveAttribute(
      "title",
      "Operately v1.8 is available. This instance is running an older version. View release notes.",
    );
  });

  it.each([
    {
      label: "English",
      resources: {},
      newLabel: "New",
      help: "Help",
      account: "Account",
      badgeTitle: "Operately v1.8 is available. This instance is running an older version. View release notes.",
      badgeText: "v1.8 available",
    },
    {
      label: "substituted",
      resources: {
        New: "Novo",
        Help: "Ajuda",
        Account: "Conta",
        "Operately {{version}} is available. This instance is running an older version. View release notes.":
          "Operately {{version}} está disponível. Esta instância está em uma versão anterior. Ver notas de lançamento.",
        "<version>{{version}}</version> available": "<version>{{version}}</version> disponível",
      },
      newLabel: "Novo",
      help: "Ajuda",
      account: "Conta",
      badgeTitle:
        "Operately v1.8 está disponível. Esta instância está em uma versão anterior. Ver notas de lançamento.",
      badgeText: "v1.8 disponível",
    },
  ])(
    "uses catalog copy for navigation chrome: $label",
    async ({ resources, newLabel, help, account, badgeTitle, badgeText }) => {
      const i18n = createInstance();
      await i18n.init({ lng: "en", resources: { en: { translation: resources } } });

      render(
        <I18nextProvider i18n={i18n}>
          <MemoryRouter>
            <CompanyNavigation {...defaultProps} showCurrentVersion availableUpdate={{ version: "v1.8" }} />
          </MemoryRouter>
        </I18nextProvider>,
      );

      expect(getByTestId("new-dropdown")).toHaveTextContent(newLabel);
      expect(getByTestId("help-dropdown")).toHaveTextContent(help);
      expect(screen.getByRole("button", { name: account })).toHaveAccessibleName(account);

      const badge = getByTestId("update-available-badge");
      expect(badge).toHaveTextContent(badgeText);
      expect(badge).toHaveAttribute("title", badgeTitle);
    },
  );
});
