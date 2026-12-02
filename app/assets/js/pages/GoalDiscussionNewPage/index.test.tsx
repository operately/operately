/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React, { act } from "react";
import "@/i18n";
import { createRoot } from "react-dom/client";
import route from "./index";
import type { NewDiscussionPage } from "turboui";

const mockCreate = jest.fn();
const mockNavigate = jest.fn();
let mockSubmit: NewDiscussionPage.Props["onSubmit"];
jest.mock("react-router", () => ({ useNavigate: () => mockNavigate }));
jest.mock("./loader", () => ({ useLoadedData: () => ({ goal: { id: "goal1", permissions: { canEdit: true } } }) }));
jest.mock("@/routes/paths", () => ({
  usePaths: () => ({ goalPath: () => "/goal", goalDiscussionPath: (id) => "/goal-discussions/" + id }),
}));
jest.mock("@/features/goals/useGoalDiscussionNavigation", () => ({ useGoalDiscussionNavigation: () => [] }));
jest.mock("@/hooks/useFormattedTimePreferences", () => ({ useFormattedTimePreferences: () => ({}) }));
jest.mock("@/hooks/useScheduleFlow", () => ({ useScheduleFlow: () => ({}) }));
jest.mock("@/hooks/useRichEditorHandlers", () => ({ useRichEditorHandlers: () => ({}) }));
jest.mock("@/models/subscriptions", () => ({
  useSubscriptionsAdapter: () => ({ notifyEveryone: false, currentSubscribersList: ["person1"] }),
}));
jest.mock("@/models/goals", () => ({ useCreateGoalDiscussion: () => ({ mutateAsync: mockCreate }) }));
jest.mock("turboui", () => ({
  NewDiscussionPage: (props: NewDiscussionPage.Props) => {
    mockSubmit = props.onSubmit;
    return null;
  },
}));

it("preserves draft recipients and navigates only after success", async () => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  const values = { title: "Discussion", message: { type: "doc" }, state: "draft" } as const;
  const root = createRoot(document.createElement("div"));
  try {
    await act(async () => root.render(<route.Page />));
    mockCreate.mockRejectedValueOnce(new Error("failed"));
    await act(async () => {
      await expect(mockSubmit(values)).rejects.toThrow("failed");
    });
    expect(mockNavigate).not.toHaveBeenCalled();
    mockCreate.mockResolvedValueOnce({ discussion: { id: "discussion1" } });
    await act(async () => {
      await mockSubmit(values);
    });
    expect(mockCreate).toHaveBeenLastCalledWith({
      goalId: "goal1",
      title: "Discussion",
      message: '{"type":"doc"}',
      sendNotificationsToEveryone: false,
      postAsDraft: true,
      subscriberIds: ["person1"],
    });
    expect(mockNavigate).toHaveBeenCalledWith("/goal-discussions/discussion1");
  } finally {
    await act(async () => root.unmount());
  }
});
