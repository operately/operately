import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { fn } from "storybook/test";
import { KpiTargetForm } from "./KpiTargetForm";
import type { Kpi } from "../ApiTypes";

const kpi: Kpi = {
  __typename: "kpi",
  id: "teams",
  name: "Weekly active teams",
  cadence: "weekly",
  unit: "teams",
  spaceId: "product",
  entries: [{ __typename: "kpi_entry", id: "oct-5", period: "2026-10-05", value: 120 }],
};
const selection = { kpi, source: { ...kpi, spaceName: "Product" }, error: false, keepBaseline: false, retry: fn() };
const editor = {
  picker: null,
  selection,
  open: fn(),
  close: fn(),
  search: fn(),
  save: fn().mockResolvedValue(undefined),
};
const meta = {
  title: "Pages/GoalPage/KPI target form",
  component: KpiTargetForm,
  args: {
    editor,
    locale: "en",
    dueDate: { date: new Date(2027, 2, 31), dateType: "day", value: "Mar 31, 2027" },
    createMore: false,
    setCreateMore: fn(),
  },
  decorators: [
    (Story) => (
      <div className="max-w-3xl p-4">
        <Story />
      </div>
    ),
  ],
} satisfies Meta<typeof KpiTargetForm>;
export default meta;
export const WithReadings: StoryObj<typeof meta> = {};
export const NoReadings: StoryObj<typeof meta> = {
  args: { editor: { ...editor, selection: { ...selection, kpi: { ...kpi, entries: [] } } } },
};
