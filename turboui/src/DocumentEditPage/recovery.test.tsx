import React from "react";
import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { DocumentEditPage } from "./index";
import { NewDocumentPage } from "../NewDocumentPage";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

const content = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "First" }] }] };
const save = jest.fn();
const onSubmit = jest.fn();
const recovery = { key: "person:document", base: "1", snapshot: null, revision: null, save };
const shared = {
  navigation: [],
  richTextHandlers: createMockRichEditorHandlers(),
  hideSubscriptions: true as const,
  cancelLink: "/",
  onSubmit,
};

function edit(options = {}) {
  return render(
    <MemoryRouter>
      <DocumentEditPage
        {...shared}
        pageTitle="Edit"
        initialTitle="Before"
        initialContent={content}
        hidePublishAction
        recovery={{ ...recovery, ...options }}
      />
    </MemoryRouter>,
  );
}

function rename(title: string) {
  fireEvent.change(screen.getByDisplayValue("Before"), { target: { value: title } });
}

beforeEach(() => {
  localStorage.clear();
  jest.clearAllMocks();
  save.mockResolvedValue("rev1");
  onSubmit.mockResolvedValue(false);
});

afterEach(() => {
  jest.useRealTimers();
  jest.restoreAllMocks();
});

it("recovers the title and rich text on another browser without submitting", async () => {
  jest.useFakeTimers();
  const first = edit();
  rename("After");
  await act(() => jest.advanceTimersByTimeAsync(5000));
  expect(save).toHaveBeenCalledTimes(1);
  expect(onSubmit).not.toHaveBeenCalled();
  first.unmount();
  localStorage.clear();
  edit({ snapshot: save.mock.calls[0][0], revision: "rev1" });
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: "Save Changes" }));
  });
  expect(onSubmit).toHaveBeenCalledWith({ title: "After", content }, { action: "save", contentChanged: true });
  expect(save).toHaveBeenCalledTimes(1);
});

it("keeps a local copy after failed submission and clears it only on success", async () => {
  jest.useFakeTimers();
  const first = edit();
  rename("After");
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: "Save Changes" }));
  });
  first.unmount();
  const second = edit();
  expect(screen.getByDisplayValue("After")).toBeTruthy();
  onSubmit.mockResolvedValue(true);
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: "Save Changes" }));
  });
  second.unmount();
  edit();
  expect(screen.getByDisplayValue("Before")).toBeTruthy();
});

it("keeps new documents separate by folder and user even before a body exists", () => {
  const create = (key: string) =>
    render(
      <MemoryRouter>
        <NewDocumentPage {...shared} pageTitle="New" recovery={{ ...recovery, key }} />
      </MemoryRouter>,
    );
  const first = create("person:folder");
  fireEvent.change(screen.getByPlaceholderText("Title..."), { target: { value: "Idea" } });
  first.unmount();
  const other = create("other:folder");
  expect(screen.queryByDisplayValue("Idea")).toBeNull();
  other.unmount();
  create("person:folder");
  expect(screen.getByDisplayValue("Idea")).toBeTruthy();
});

it("warns if neither browser nor server can save and retries when online", async () => {
  jest.useFakeTimers();
  jest.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
    throw new Error("quota");
  });
  save.mockRejectedValueOnce(new Error("offline"));
  edit();
  rename("Offline");
  await act(() => jest.advanceTimersByTimeAsync(5000));
  expect(screen.getByRole("alert")).toBeTruthy();
  await act(async () => {
    window.dispatchEvent(new Event("online"));
  });
  await waitFor(() => expect(save).toHaveBeenCalledTimes(2));
  expect(screen.queryByRole("alert")).toBeNull();
});

it("requires a decision when the shared document changed", () => {
  const first = edit();
  rename("After");
  first.unmount();
  edit({ base: "2" });
  expect(screen.queryByDisplayValue("After")).toBeNull();
  fireEvent.click(screen.getByRole("button", { name: "Restore my edits" }));
  expect(screen.getByDisplayValue("After")).toBeTruthy();
});

it("serializes final cleanup behind a pending autosave", async () => {
  jest.useFakeTimers();
  let finish: (revision: string) => void = () => {};
  save.mockImplementationOnce(
    () =>
      new Promise<string>((resolve) => {
        finish = resolve;
      }),
  );
  onSubmit.mockResolvedValue(true);
  const first = edit();
  rename("Saved");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: "Save Changes" }));
  });
  first.unmount();
  expect(save).toHaveBeenCalledTimes(1);
  await act(async () => {
    finish("ack");
  });
  expect(save).toHaveBeenLastCalledWith(null, "ack");
  expect(localStorage.length).toBe(0);
});

it("does not silently upload an old browser copy over a newer server copy", async () => {
  jest.useFakeTimers();
  const first = edit();
  rename("Offline");
  first.unmount();
  const snapshot = JSON.stringify({ base: "1", title: "Other browser", content });
  edit({ snapshot, revision: "other" });
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).not.toHaveBeenCalled();
  expect(screen.getByRole("button", { name: "Restore my edits" })).toBeTruthy();
});

it("attempts a final server write on navigation when browser storage is unavailable", async () => {
  jest.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
    throw new Error("quota");
  });
  const first = edit();
  rename("Only copy");
  first.unmount();
  await act(async () => {});
  expect(save).toHaveBeenCalledWith(expect.stringContaining("Only copy"), null);
});

it("keeps edits typed while the previous save was pending", async () => {
  jest.useFakeTimers();
  let finish: (ok: boolean) => void = () => {};
  onSubmit.mockImplementationOnce(
    () =>
      new Promise<boolean>((resolve) => {
        finish = resolve;
      }),
  );
  const first = edit();
  rename("Submitted");
  fireEvent.click(screen.getByRole("button", { name: "Save Changes" }));
  fireEvent.change(screen.getByDisplayValue("Submitted"), { target: { value: "Still editing" } });
  await act(async () => {
    finish(true);
  });
  first.unmount();
  edit();
  expect(screen.getByDisplayValue("Still editing")).toBeTruthy();
});

it("can discard a stale browser copy without deleting the other device's copy", () => {
  jest.useFakeTimers();
  const first = edit();
  rename("Offline");
  first.unmount();
  const snapshot = JSON.stringify({ base: "1", title: "Other browser", content });
  edit({ snapshot, revision: "other" });
  fireEvent.click(screen.getByRole("button", { name: "Discard my edits" }));
  expect(save).not.toHaveBeenCalled();
  expect(screen.getByDisplayValue("Other browser")).toBeTruthy();
});

it("can discard restored edits without submitting the shared document", async () => {
  const snapshot = JSON.stringify({ base: "1", title: "Recovered", content });
  edit({ snapshot, revision: "restored" });
  await act(async () => {
    fireEvent.click(screen.getByRole("button", { name: "Discard my edits" }));
  });
  expect(save).toHaveBeenCalledWith(null, "restored");
  expect(onSubmit).not.toHaveBeenCalled();
});
