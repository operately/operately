import React from "react";
import { configure, fireEvent, render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import { AccountAccessDialog } from "./index";

configure({ testIdAttribute: "data-test-id" });

function startReview() {
  const onReview = jest.fn().mockRejectedValueOnce(new Error("Review failed")).mockResolvedValueOnce({ success: true });
  const props = {
    account: { fullName: "Alex Martin", email: "alex@example.com" },
    canReview: true,
    data: { version: 0, incidents: [] },
    formattedTimePreferences: defaultFormattedTimePreferences,
    onClose: jest.fn(),
    onRetry: jest.fn(),
    onReview,
  };
  const { rerender } = render(<AccountAccessDialog {...props} loadFailed={false} />);
  fireEvent.click(screen.getByTestId("suspend-account"));
  fireEvent.change(screen.getByRole("textbox"), { target: { value: "Investigating unusual activity" } });
  fireEvent.click(screen.getByTestId("submit-review"));
  return { onReview, props, rerender };
}

it("keeps the reason and original review available for retry after a failed submission", async () => {
  const { onReview, props, rerender } = startReview();
  expect(await screen.findByTestId("review-error")).toBeInTheDocument();
  rerender(<AccountAccessDialog {...props} loadFailed />);
  expect(screen.getByRole("textbox")).toHaveValue("Investigating unusual activity");
  rerender(<AccountAccessDialog {...props} loadFailed={false} />);
  fireEvent.click(screen.getByTestId("submit-review"));
  expect(await screen.findByTestId("suspend-account")).toBeInTheDocument();
  expect(onReview).toHaveBeenNthCalledWith(2, {
    action: "suspend",
    reason: "Investigating unusual activity",
    version: 0,
  });
  expect(screen.queryByTestId("review-error")).toBeNull();
});

it("requires a fresh decision after history changes but keeps the reason for the same action", async () => {
  const { onReview, props, rerender } = startReview();
  await screen.findByTestId("review-error");
  rerender(<AccountAccessDialog {...props} data={{ version: 1, incidents: [] }} loadFailed={false} />);
  expect(screen.queryByTestId("submit-review")).toBeNull();
  fireEvent.click(screen.getByTestId("suspend-account"));
  expect(screen.getByRole("textbox")).toHaveValue("Investigating unusual activity");
  fireEvent.click(screen.getByTestId("submit-review"));
  await screen.findByTestId("suspend-account");
  expect(onReview).toHaveBeenNthCalledWith(2, expect.objectContaining({ version: 1 }));
});
