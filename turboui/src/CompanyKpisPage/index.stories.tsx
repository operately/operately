import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, fn, userEvent, within } from "storybook/test";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import { CompanyKpisPage } from ".";

const meta = {
  title: "KPIs/Company KPIs",
  component: CompanyKpisPage,
  args: {
    workMapPath: "/work-map",
    kpiPath: (kpi) => `/spaces/${kpi.spaceId}/kpis/${kpi.id}`,
    goalPath: (id) => `/goals/${id}`,
    formattedTimePreferences: defaultFormattedTimePreferences,
    spaces: [{ id: "product", name: "Product" }],
    goals: [],
    onOpenGoals: fn(),
    createSpaces: [],
    query: "",
    space: "",
    goal: "",
    page: 1,
    lastPage: 1,
    loading: false,
    error: false,
    retry: fn(),
    onQueryChange: fn(),
    onSpaceChange: fn(),
    onGoalChange: fn(),
    onClear: fn(),
    onPageChange: fn(),
    results: { kpis: [], pinnedCount: 0, totalCount: 0, spaceCount: 0 },
  },
} satisfies Meta<typeof CompanyKpisPage>;

export default meta;

type Story = StoryObj<typeof meta>;

export const WithResults: Story = {
  args: {
    goals: [{ id: "growth", name: "Grow weekly active teams" }],
    createSpaces: [{ id: "product", name: "Product", path: "/spaces/product/kpis?new=true" }],
    results: {
      totalCount: 1,
      spaceCount: 1,
      pinnedCount: 1,
      kpis: [
        {
          __typename: "company_kpi_row",
          champion: null,
          pinned: true,
          activeGoals: [{ id: "growth", name: "Grow weekly active teams" }],
          kpi: {
            __typename: "work_map_kpi",
            id: "teams",
            name: "Weekly active teams",
            unit: "teams",
            spaceId: "product",
            spaceName: "Product",
            cadence: "weekly",
            value: 133,
            period: "2026-12-07",
            recentValues: [120, 125, 126, 128, 130, 133],
          },
        },
      ],
    },
  },
};

export const Empty: Story = {
  play: async ({ canvasElement }) => {
    await expect(canvasElement.querySelector('[data-test-id="total-kpi-count"]')).toHaveTextContent(/\b0\b/);
    await expect(canvasElement.querySelector('[data-test-id="new-company-kpi"]')).not.toBeInTheDocument();
    await expect(canvasElement.querySelector('[data-test-id="clear-kpi-filters"]')).not.toBeInTheDocument();
  },
};
export const Filtered: Story = {
  args: { query: "revenue" },
  play: async ({ canvasElement, args }) => {
    const clear = canvasElement.querySelector('[data-test-id="clear-kpi-filters"]');
    if (!clear) throw new Error("Missing filter reset button");
    await userEvent.click(clear);
    await expect(args.onClear).toHaveBeenCalled();
  },
};
export const Loading: Story = {
  args: { results: undefined, loading: true },
  play: async ({ canvasElement }) => {
    await expect(within(canvasElement).getByRole("status")).toBeVisible();
  },
};
export const ErrorState: Story = {
  args: { results: undefined, error: true },
  play: async ({ canvasElement, args }) => {
    const alert = within(canvasElement).getByRole("alert");
    await userEvent.click(within(alert).getByRole("button"));
    await expect(args.retry).toHaveBeenCalled();
  },
};

export const FilterOptionsError: Story = {
  args: { ...WithResults.args, retryOptions: fn() },
  play: async ({ canvasElement, args }) => {
    const canvas = within(canvasElement);
    await expect(canvas.getByRole("table")).toBeVisible();
    await userEvent.click(within(canvas.getByRole("alert")).getByRole("button"));
    await expect(args.retryOptions).toHaveBeenCalled();
  },
};

export const PinSettingsError: Story = {
  args: { ...WithResults.args, retryPins: fn() },
  play: async ({ canvasElement, args }) => {
    const canvas = within(canvasElement);
    await expect(canvas.getByRole("table")).toBeVisible();
    await userEvent.click(within(canvas.getByRole("alert")).getByRole("button"));
    await expect(args.retryPins).toHaveBeenCalled();
  },
};
