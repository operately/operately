import React from "react";
import { configure, fireEvent, render, screen, waitFor } from "@testing-library/react";
import "@testing-library/jest-dom";
import { setupTestCatalog } from "../../test/i18n";
import { KpiTargetForm, type KpiTargetEditor } from "./KpiTargetForm";
import type { Kpi } from "../ApiTypes";

setupTestCatalog();
configure({ testIdAttribute: "data-test-id" });

const kpi: Kpi = {
  __typename: "kpi",
  id: "teams",
  name: "Weekly active teams",
  cadence: "weekly",
  unit: "teams",
  spaceId: "product",
  entries: [
    { __typename: "kpi_entry", id: "first", period: "2026-10-05", value: 120 },
    { __typename: "kpi_entry", id: "latest", period: "2026-10-12", value: 130 },
  ],
};
function setup(
  overrides: Partial<NonNullable<KpiTargetEditor["selection"]>> = {},
  props: Partial<React.ComponentProps<typeof KpiTargetForm>> = {},
) {
  const editor: KpiTargetEditor = {
    search: jest.fn(),
    picker: null,
    open: jest.fn(),
    close: jest.fn(),
    save: jest.fn().mockResolvedValue(undefined),
    selection: { source: kpi, kpi, keepBaseline: false, error: false, retry: jest.fn(), ...overrides },
  };
  const formProps = { editor, locale: "en", dueDate: null, createMore: false, setCreateMore: () => {}, ...props };
  const { rerender } = render(<KpiTargetForm {...formProps} />);
  return {
    editor,
    rerenderSelection: (selection: KpiTargetEditor["selection"]) =>
      rerender(<KpiTargetForm {...formProps} editor={{ ...editor, selection }} />),
  };
}
const amount = (value: string) => fireEvent.change(screen.getByRole("spinbutton"), { target: { value } });
const submit = () => fireEvent.click(screen.getByTestId("save-kpi-target"));

it("previews and saves a percentage against the selected historical entry, then opens the picker for another target", async () => {
  const { editor } = setup(
    {},
    { createMore: true, dueDate: { date: new Date(2027, 2, 31), dateType: "day", value: "Mar 31, 2027" } },
  );
  fireEvent.click(screen.getByTestId("kpi-start"));
  fireEvent.click(screen.getByRole("button", { name: /120 teams/ }));
  amount("20");
  expect(screen.getByTestId("kpi-target-preview")).toHaveTextContent(/144 teams.*2027/);
  submit();

  await waitFor(() =>
    expect(editor.save).toHaveBeenCalledWith({ name: kpi.name, baselineEntryId: "first", percentageChange: 20 }, true),
  );
});

it("requires a different absolute value for a zero baseline on an undated goal", async () => {
  const { editor } = setup({
    kpi: { ...kpi, entries: [{ __typename: "kpi_entry", id: "zero", period: "2026-12-01", value: 0 }] },
  });
  amount("0");
  submit();
  expect(await screen.findByRole("alert")).toBeVisible();
  expect(editor.save).not.toHaveBeenCalled();
  amount("-4");
  expect(screen.getByTestId("kpi-target-preview")).toHaveTextContent("-4 teams");
  submit();
  await waitFor(() =>
    expect(editor.save).toHaveBeenCalledWith({ name: kpi.name, baselineEntryId: "zero", targetValue: -4 }, false),
  );
});

it("keeps an edited target's saved baseline after all KPI entries are deleted", async () => {
  const { editor } = setup({
    kpi: { ...kpi, entries: [] },
    keepBaseline: true,
    target: {
      id: "target",
      name: "Growth",
      unit: "teams",
      from: -100,
      to: -80,
      value: null,
      index: 0,
      mode: "view",
      baselinePeriod: "2026-10-05",
    },
  });
  fireEvent.click(screen.getByTestId("kpi-change"));
  fireEvent.click(screen.getByRole("button", { name: "Decrease by" }));
  amount("10");
  expect(screen.getByTestId("kpi-target-preview")).toHaveTextContent("-110 teams");
  submit();
  await waitFor(() =>
    expect(editor.save).toHaveBeenCalledWith(
      { name: "Growth", percentageChange: -10, baselineEntryId: undefined },
      false,
    ),
  );
});

it("requires a recorded reading when creating a target", () => {
  setup({ kpi: { ...kpi, entries: [] } });
  expect(screen.getByTestId("save-kpi-target")).toBeDisabled();
  expect(screen.queryByRole("spinbutton")).not.toBeInTheDocument();
});

it("preserves the draft through a failed refresh and retry", async () => {
  const selection = { source: kpi, kpi, keepBaseline: false, error: false, retry: jest.fn() };
  const { editor, rerenderSelection } = setup(selection);
  fireEvent.click(screen.getByTestId("kpi-start"));
  fireEvent.click(screen.getByRole("button", { name: /120 teams/ }));
  amount("15");

  rerenderSelection({ ...selection, error: true });
  fireEvent.click(screen.getByRole("button", { name: "Retry" }));
  expect(selection.retry).toHaveBeenCalled();
  rerenderSelection(selection);

  submit();
  await waitFor(() =>
    expect(editor.save).toHaveBeenCalledWith({ name: kpi.name, baselineEntryId: "first", percentageChange: 15 }, false),
  );
});
