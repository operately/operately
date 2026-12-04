import React from "react";
import { configure, render, screen, within } from "@testing-library/react";
import "@testing-library/jest-dom";

import type { Task } from "../TaskBoard/types";
import { DONE_STATUS, PENDING_STATUS, mockPeople } from "../TaskBoard/tests/mockData";
import { TaskCard } from "./TaskCard";

configure({ testIdAttribute: "data-test-id" });

const dueDate = (day: number): Task["dueDate"] => ({
  date: new Date(2026, 11, day),
  dateType: "day",
  value: `2026-12-${String(day).padStart(2, "0")}`,
});

const task: Task = {
  id: "late-task",
  title: "A long task title that must not hide its overdue state when the calendar card is compact",
  status: PENDING_STATUS,
  description: null,
  link: "#",
  assignees: Object.values(mockPeople).slice(0, 3),
  milestone: null,
  dueDate: dueDate(3),
  type: "project",
};

const overdueIndicator = () => screen.queryByTestId("calendar-task-overdue");

describe("TaskCard overdue state", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    jest.setSystemTime(new Date("2026-12-04T12:00:00Z"));
  });

  afterEach(() => jest.useRealTimers());

  it.each([false, true])("shows overdue alongside status in expanded=%s cards", (expanded) => {
    render(<TaskCard task={task} expanded={expanded} timezone="UTC" />);

    const card = screen.getByTestId("calendar-task-late-task");
    expect(overdueIndicator()).toHaveTextContent("Overdue");
    expect(card).toHaveAttribute("data-task-status", PENDING_STATUS.value);
    expect(within(card).getByTestId("calendar-task-status-label")).toBeVisible();
    expect(screen.getByRole("img", { name: /,/ })).toBeInTheDocument();
    expect(card).toHaveAttribute("title", expect.stringContaining("Overdue"));
  });

  it("compares the date to today in the calendar timezone", () => {
    jest.setSystemTime(new Date("2026-12-03T23:30:00Z"));
    const { rerender } = render(<TaskCard task={task} timezone="America/Los_Angeles" />);
    expect(overdueIndicator()).not.toBeInTheDocument();

    rerender(<TaskCard task={task} timezone="Asia/Tokyo" />);
    expect(overdueIndicator()).toBeInTheDocument();
  });

  it.each([
    ["today", dueDate(4), PENDING_STATUS],
    ["future", dueDate(5), PENDING_STATUS],
    ["undated", null, PENDING_STATUS],
    ["completed", dueDate(3), DONE_STATUS],
    ["custom closed", dueDate(3), { ...DONE_STATUS, value: "custom_closed" }],
  ])("does not mark %s tasks overdue", (_case, date, status) => {
    render(<TaskCard task={{ ...task, dueDate: date, status }} timezone="UTC" />);
    expect(overdueIndicator()).not.toBeInTheDocument();
  });

  it("treats a missing status as open", () => {
    render(<TaskCard task={{ ...task, status: null }} timezone="UTC" />);
    const card = screen.getByTestId("calendar-task-late-task");

    expect(overdueIndicator()).toBeInTheDocument();
    expect(card).not.toHaveAttribute("data-task-status");
    expect(within(card).getByTestId("calendar-task-status-label")).toBeVisible();
  });

  it("updates the indicator when the task is completed, rescheduled, and reopened", () => {
    const { rerender } = render(<TaskCard task={task} timezone="UTC" />);
    expect(overdueIndicator()).toBeInTheDocument();

    rerender(<TaskCard task={{ ...task, status: DONE_STATUS }} timezone="UTC" />);
    expect(overdueIndicator()).not.toBeInTheDocument();

    rerender(<TaskCard task={{ ...task, dueDate: dueDate(5) }} timezone="UTC" />);
    expect(overdueIndicator()).not.toBeInTheDocument();

    rerender(<TaskCard task={task} timezone="UTC" />);
    expect(overdueIndicator()).toBeInTheDocument();
  });
});
