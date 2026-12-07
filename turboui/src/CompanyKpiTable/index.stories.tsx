import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent, within } from "storybook/test";
import type { CompanyKpiRow } from "../ApiTypes";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import { asApiPerson, genPeople } from "../utils/storybook/genPeople";
import { CompanyKpiTable } from ".";

const champions = genPeople(2).map(asApiPerson);
const growth = { id: "growth", name: "Growth" };
const product = { id: "product", name: "Product" };

function row(
  space: typeof growth,
  id: string,
  name: string,
  unit: string,
  recentValues: number[],
  fields: Partial<Pick<CompanyKpiRow, "champion" | "activeGoals" | "pinned">> = {},
): CompanyKpiRow {
  return {
    __typename: "company_kpi_row",
    kpi: {
      __typename: "work_map_kpi",
      id,
      name,
      unit,
      spaceId: space.id,
      spaceName: space.name,
      cadence: space.id === growth.id ? "weekly" : "monthly",
      value: recentValues.at(-1) ?? null,
      period: recentValues.length ? "2026-12-07" : null,
      recentValues,
    },
    champion: null,
    activeGoals: [],
    pinned: false,
    ...fields,
  };
}

const rows = [
  row(growth, "active-teams", "Weekly active teams", "teams", [120, 126, 128, 133], {
    pinned: true,
    champion: champions[0],
    activeGoals: [
      { id: "grow-teams", name: "Grow active teams" },
      { id: "retain-teams", name: "Retain new teams" },
    ],
  }),
  row(growth, "churn", "Customer churn", "%", [0], { champion: champions[1] }),
  row(product, "activation", "Activation rate", "%", []),
];

const meta = {
  title: "KPIs/Company KPI table",
  component: CompanyKpiTable,
  decorators: [
    (Story) => (
      <div className="mx-auto max-w-6xl p-4">
        <Story />
      </div>
    ),
  ],
  args: {
    kpis: rows,
    totalCount: 3,
    spaceCount: 2,
    pinnedCount: 1,
    workMapV2Enabled: true,
    formattedTimePreferences: defaultFormattedTimePreferences,
    kpiPath: (kpi) => `/spaces/${kpi.spaceId}/kpis/${kpi.id}`,
    goalPath: (id) => `/goals/${id}`,
  },
} satisfies Meta<typeof CompanyKpiTable>;

export default meta;
type Story = StoryObj<typeof meta>;

export const GroupedBySpace: Story = {
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement);
    const growthRows = within(canvas.getByRole("rowgroup", { name: growth.name }));
    const productRows = within(canvas.getByRole("rowgroup", { name: product.name }));
    await expect(growthRows.getByRole("link", { name: "Weekly active teams" })).toHaveAttribute(
      "href",
      "/spaces/growth/kpis/active-teams",
    );
    await expect(growthRows.getByRole("link", { name: "Grow active teams" })).toHaveAttribute(
      "href",
      "/goals/grow-teams",
    );
    await expect(growthRows.getByRole("link", { name: "Retain new teams" })).toHaveAttribute(
      "href",
      "/goals/retain-teams",
    );
    await expect(growthRows.getByText("0%")).toBeVisible();
    await expect(productRows.getByRole("link", { name: "Activation rate" })).toHaveAttribute(
      "href",
      "/spaces/product/kpis/activation",
    );
    await expect(canvas.getAllByRole("img", { name: "Pinned to company Work Map" })).toHaveLength(1);
    const toggle = growthRows.getByRole("button", { expanded: true });
    await userEvent.click(toggle);
    await expect(growthRows.queryByRole("link")).not.toBeInTheDocument();
    await expect(productRows.getByRole("link")).toBeVisible();
    await userEvent.click(toggle);
    await expect(growthRows.getByRole("link", { name: "Weekly active teams" })).toBeVisible();
  },
};

export const LaterPage: Story = {
  args: { kpis: rows.slice(2) },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement);
    const productRows = within(canvas.getByRole("rowgroup", { name: product.name }));
    await expect(productRows.getByRole("button")).toHaveTextContent(/\b1\b/);
    await expect(canvasElement.querySelector('[data-test-id="total-kpi-count"]')).toHaveTextContent(/\b3\b/);
    await expect(canvasElement.querySelector('[data-test-id="total-space-count"]')).toHaveTextContent(/\b2\b/);
    await expect(canvasElement.querySelector('[data-test-id="pinned-kpi-count"]')).toHaveTextContent(/\b1\b/);
    await expect(canvas.getAllByRole("link")).toHaveLength(1);
  },
};

export const NoMatches: Story = { args: { kpis: [], totalCount: 0, spaceCount: 0, pinnedCount: 0 } };

export const FeatureDisabled: Story = {
  args: { workMapV2Enabled: false },
  play: async ({ canvasElement }) => {
    await expect(within(canvasElement).queryByRole("table")).not.toBeInTheDocument();
    await expect(within(canvasElement).queryByRole("link")).not.toBeInTheDocument();
  },
};

export const Narrow: Story = { globals: { viewport: { value: "mobile1", isRotated: false } } };
