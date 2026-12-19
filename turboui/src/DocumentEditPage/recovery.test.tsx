import React from "react";
import { act, configure, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import * as Forms from "../Forms";
import { dismissToast, showErrorToast, showSuccessToast } from "../Toasts";
import { DocumentAutosave } from "./DocumentRecovery";
import { RecoverySession } from "./RecoverySession";
import { DocumentEditPage } from "./index";
import { NewDocumentPage } from "../NewDocumentPage";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

configure({ testIdAttribute: "data-test-id" });

jest.mock("../Toasts", () => ({ showSuccessToast: jest.fn(), showErrorToast: jest.fn(), dismissToast: jest.fn() }));

const content = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "First" }] }] };
const save = jest.fn();
const onSubmit = jest.fn();
const recovery = {
  key: "person:document",
  base: "1",
  snapshot: null,
  revision: null,
  updatedAt: null,
  formattedTimePreferences: defaultFormattedTimePreferences,
  save,
};
const shared = {
  navigation: [],
  richTextHandlers: createMockRichEditorHandlers(),
  hideSubscriptions: true as const,
  cancelLink: "/",
  onSubmit,
};

function edit(options = {}) {
  return render(editor(options));
}

function editor(options = {}) {
  return (
    <MemoryRouter>
      <DocumentEditPage
        {...shared}
        pageTitle="Edit"
        initialTitle="Before"
        initialContent={content}
        hidePublishAction
        recovery={{ ...recovery, ...options }}
      />
    </MemoryRouter>
  );
}

function rename(title: string) {
  fireEvent.change(screen.getByDisplayValue("Before"), { target: { value: title } });
}

beforeEach(() => {
  localStorage.clear();
  jest.clearAllMocks();
  save.mockResolvedValue({ revision: "rev1" });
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
  expect(showSuccessToast).not.toHaveBeenCalled();
  const updatedAt = new Date().toISOString();
  edit({ snapshot: save.mock.calls[0][0], revision: "rev1", updatedAt });
  expect(screen.getByRole("dialog").querySelector("time")?.dateTime).toBe(updatedAt);
  expect(screen.queryByDisplayValue("After")).toBeNull();
  expect(showSuccessToast).not.toHaveBeenCalled();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(showSuccessToast).toHaveBeenCalledTimes(1);
  expect(screen.queryByTestId("recovery-restored")).toBeNull();
  await act(async () => {
    fireEvent.click(screen.getByTestId("submit"));
  });
  expect(onSubmit).toHaveBeenCalledWith({ title: "After", content }, { action: "save", contentChanged: true });
  expect(save).toHaveBeenCalledTimes(1);
});

it("keeps a local copy after failed submission and clears it only on success", async () => {
  jest.useFakeTimers();
  const first = edit();
  rename("After");
  await act(async () => {
    fireEvent.click(screen.getByTestId("submit"));
  });
  first.unmount();
  const second = edit();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("After")).toBeTruthy();
  onSubmit.mockResolvedValue(true);
  await act(async () => {
    fireEvent.click(screen.getByTestId("submit"));
  });
  second.unmount();
  edit();
  expect(screen.getByDisplayValue("Before")).toBeTruthy();
});

it("keeps new documents separate by hub and user even before a body exists", () => {
  const create = (key: string) =>
    render(
      <MemoryRouter>
        <NewDocumentPage {...shared} pageTitle="New" recovery={{ ...recovery, key }} />
      </MemoryRouter>,
    );
  const first = create("person:new:hub");
  fireEvent.change(screen.getByTestId("title"), { target: { value: "Idea" } });
  first.unmount();
  const other = create("other:new:hub");
  expect(screen.queryByDisplayValue("Idea")).toBeNull();
  other.unmount();
  create("person:new:hub");
  expect(screen.queryByDisplayValue("Idea")).toBeNull();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("Idea")).toBeTruthy();
  expect(showSuccessToast).toHaveBeenCalledTimes(1);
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
  expect(showErrorToast).toHaveBeenCalledTimes(1);
  expect(screen.queryByRole("alert")).toBeNull();
  await act(async () => {
    window.dispatchEvent(new Event("online"));
  });
  await waitFor(() => expect(save).toHaveBeenCalledTimes(2));
  expect(dismissToast).toHaveBeenCalled();
});

it("shows one error toast while edits keep failing to sync", async () => {
  jest.useFakeTimers();
  save.mockRejectedValueOnce(new Error("offline")).mockRejectedValueOnce(new Error("offline"));
  edit();
  rename("Offline");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  fireEvent.change(screen.getByDisplayValue("Offline"), { target: { value: "More edits" } });
  await act(() => jest.advanceTimersByTimeAsync(16000));
  expect(save).toHaveBeenCalledTimes(2);
  expect(showErrorToast).toHaveBeenCalledTimes(1);
  expect(screen.queryByTestId("recovery-local")).toBeNull();
});

it("requires a decision when the shared document changed", () => {
  const first = edit();
  rename("After");
  first.unmount();
  edit({ base: "2" });
  expect(screen.queryByDisplayValue("After")).toBeNull();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("After")).toBeTruthy();
});

it("does not announce a restore while discarding an older server copy", async () => {
  const snapshot = JSON.stringify({ base: "0", title: "Old edits", content });
  edit({ snapshot, revision: "old" });
  fireEvent.click(screen.getByTestId("recovery-discard"));
  await act(async () => {});
  expect(showSuccessToast).not.toHaveBeenCalled();
});

it("serializes final cleanup behind a pending autosave", async () => {
  jest.useFakeTimers();
  const autosave = Promise.withResolvers<{ revision: string }>();
  save.mockReturnValueOnce(autosave.promise);
  onSubmit.mockResolvedValue(true);
  const first = edit();
  rename("Saved");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  await act(async () => {
    fireEvent.click(screen.getByTestId("submit"));
  });
  first.unmount();
  expect(save).toHaveBeenCalledTimes(1);
  await act(async () => {
    autosave.resolve({ revision: "ack" });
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
  const updatedAt = "2026-10-01T12:30:00Z";
  edit({ snapshot, revision: "other", updatedAt });
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).not.toHaveBeenCalled();
  const dialog = screen.getByRole("dialog");
  expect(dialog).toBe(screen.getByTestId("recovery-conflict-browser"));
  const times = dialog.querySelectorAll("time");
  expect(times).toHaveLength(2);
  expect(times[0]?.dateTime).not.toBe(updatedAt);
  expect(times[1]?.dateTime).toBe(updatedAt);
  expect(dialog.contains(document.activeElement)).toBe(true);
  expect(document.activeElement?.closest("button")).toBeNull();
  fireEvent.keyDown(document, { key: "Escape" });
  fireEvent.click(dialog);
  expect(screen.getByRole("dialog")).toBe(dialog);
  expect(save).not.toHaveBeenCalled();
  expect(localStorage.length).toBe(1);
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
  fireEvent.click(screen.getByTestId("submit"));
  fireEvent.change(screen.getByDisplayValue("Submitted"), { target: { value: "Still editing" } });
  await act(async () => {
    finish(true);
  });
  first.unmount();
  edit();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("Still editing")).toBeTruthy();
});

it("can discard a stale browser copy without deleting the other device's copy", () => {
  jest.useFakeTimers();
  const first = edit();
  rename("Offline");
  first.unmount();
  const snapshot = JSON.stringify({ base: "1", title: "Other browser", content });
  edit({ snapshot, revision: "other" });
  fireEvent.click(screen.getByTestId("recovery-discard"));
  expect(screen.queryByRole("dialog")).toBeNull();
  expect(save).not.toHaveBeenCalled();
  expect(screen.getByDisplayValue("Other browser")).toBeTruthy();
});

it("does not restore discarded edits when the editor closes before cleanup finishes", async () => {
  const cleanup = Promise.withResolvers<{ revision: null }>();
  save.mockReturnValueOnce(cleanup.promise);
  const snapshot = JSON.stringify({ base: "1", title: "Recovered", content });
  const first = edit({ snapshot, revision: "restored" });
  fireEvent.click(screen.getByTestId("recovery-restore"));
  fireEvent.change(screen.getByDisplayValue("Recovered"), { target: { value: "Edited again" } });
  fireEvent.click(screen.getByTestId("cancel"));
  first.unmount();

  expect(save).toHaveBeenCalledWith(null, "restored");
  expect(onSubmit).not.toHaveBeenCalled();
  await act(async () => cleanup.resolve({ revision: null }));

  edit();
  expect(screen.getByDisplayValue("Before")).toBeTruthy();
});

it("requires a separate decision for a newer server copy when the shared document also changed", async () => {
  jest.useFakeTimers();
  const first = edit();
  rename("Browser edit");
  first.unmount();
  const snapshot = JSON.stringify({ base: "2", title: "Server edit", content });
  edit({ base: "3", snapshot, revision: "other" });
  fireEvent.click(screen.getByTestId("recovery-discard"));
  expect(save).not.toHaveBeenCalled();
  expect(localStorage.length).toBe(0);
  expect(screen.getByTestId("recovery-conflict-server")).toBeTruthy();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("Server edit")).toBeTruthy();
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).toHaveBeenCalledWith(expect.stringContaining("Server edit"), "other");
});

it("waits for the first successful read and resolves divergent edits before writing", async () => {
  jest.useFakeTimers();
  const view = edit({ readFailed: true });
  rename("Offline changes");
  await act(() => jest.advanceTimersByTimeAsync(16000));
  expect(save).not.toHaveBeenCalled();
  expect(localStorage.length).toBe(1);
  const snapshot = JSON.stringify({ base: "1", title: "Other device", content });
  view.rerender(editor({ snapshot, revision: "remote" }));
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).not.toHaveBeenCalled();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("Offline changes")).toBeTruthy();
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).toHaveBeenCalledWith(expect.stringContaining("Offline changes"), "remote");
  expect(localStorage.length).toBe(0);
});

it("uploads pending work after the first successful read finds no server copy", async () => {
  jest.useFakeTimers();
  const view = edit({ readFailed: true });
  rename("New offline draft");
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).not.toHaveBeenCalled();
  view.rerender(editor());
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).toHaveBeenCalledWith(expect.stringContaining("New offline draft"), null);
});

it("retains the known revision through an offline reload", async () => {
  jest.useFakeTimers();
  const first = edit({ revision: "old" });
  rename("Offline edit");
  first.unmount();
  const view = edit({ readFailed: true });
  fireEvent.click(screen.getByTestId("recovery-restore"));
  fireEvent.change(screen.getByDisplayValue("Offline edit"), { target: { value: "More edits" } });
  view.rerender(editor({ revision: "old", snapshot: JSON.stringify({ base: "1", title: "Older", content }) }));
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(save).toHaveBeenCalledWith(expect.stringContaining("More edits"), "old");
});

it("captures text and finished attachments while an upload is pending", async () => {
  jest.useFakeTimers();
  const original = { title: "Before", content };
  const session = new RecoverySession(recovery, original);
  const text = { type: "text", text: "More text" };
  const pending = { type: "blob", attrs: { status: "uploading", src: "blob:temporary" } };
  const complete = { type: "blob", attrs: { status: "uploaded", id: "done" } };
  const body = (nodes: unknown[]) => ({ type: "doc", content: [{ type: "paragraph", content: nodes }] });
  function UploadingForm() {
    const form = Forms.useForm({ fields: original, submit: async () => true });
    React.useEffect(() => {
      form.actions.setState("uploading");
      form.actions.setValue("title", "Uploading");
      form.actions.setValue("content", body([text, pending, complete]));
    }, []);
    return (
      <Forms.Form form={form}>
        <DocumentAutosave session={session} />
      </Forms.Form>
    );
  }
  render(<UploadingForm />);
  const local = JSON.parse(localStorage.getItem("operately:document-recovery:person:document") ?? "null");
  expect(local).toMatchObject({ title: "Uploading", content: body([text, complete]) });
  await act(() => jest.advanceTimersByTimeAsync(3000));
  expect(JSON.parse(save.mock.calls[0][0])).toMatchObject({ title: "Uploading", content: body([text, complete]) });
});

function otherCopy(revision: string) {
  return { revision, updatedAt: null, snapshot: JSON.stringify({ base: "1", title: "Other browser", content }) };
}

it("pauses on a stale save and keeps edits typed while the other copy loads", async () => {
  jest.useFakeTimers();
  const refresh = Promise.withResolvers<{ conflict: ReturnType<typeof otherCopy> }>();
  save.mockReturnValueOnce(refresh.promise);
  edit();
  rename("Local");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  fireEvent.change(screen.getByDisplayValue("Local"), { target: { value: "Still editing" } });
  await act(async () => refresh.resolve({ conflict: otherCopy("new") }));
  await act(() => jest.advanceTimersByTimeAsync(30000));
  expect(save).toHaveBeenCalledTimes(1);
  expect(localStorage.length).toBe(1);
  expect(screen.getByTestId("recovery-conflict-browser")).toBeTruthy();

  fireEvent.click(screen.getByTestId("recovery-restore"));
  expect(screen.getByDisplayValue("Still editing")).toBeTruthy();
  await act(() => jest.advanceTimersByTimeAsync(2500));
  expect(save).toHaveBeenLastCalledWith(expect.stringContaining("Still editing"), "new");
  expect(localStorage.length).toBe(0);
});

it("protects a second remote change and resumes autosave after choosing the other copy", async () => {
  jest.useFakeTimers();
  save.mockResolvedValueOnce({ conflict: otherCopy("new") }).mockResolvedValueOnce({ conflict: otherCopy("newer") });
  edit({ revision: "old" });
  rename("Local");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  fireEvent.click(screen.getByTestId("recovery-restore"));
  await act(() => jest.advanceTimersByTimeAsync(2500));
  expect(save).toHaveBeenLastCalledWith(expect.stringContaining("Local"), "new");
  fireEvent.click(screen.getByTestId("recovery-discard"));
  expect(localStorage.length).toBe(0);
  expect(save).toHaveBeenCalledTimes(2);
  fireEvent.change(screen.getByDisplayValue("Other browser"), { target: { value: "Continue" } });
  await act(() => jest.advanceTimersByTimeAsync(2500));
  expect(save).toHaveBeenLastCalledWith(expect.stringContaining("Continue"), "newer");
});

it("never retries a stale discard against the other browser's revision", async () => {
  jest.useFakeTimers();
  save.mockResolvedValueOnce({ conflict: otherCopy("new") });
  edit({ revision: "old" });
  rename("Local");
  fireEvent.click(screen.getByTestId("cancel"));
  await act(() => jest.advanceTimersByTimeAsync(30000));
  expect(save).toHaveBeenCalledTimes(1);
  expect(save).toHaveBeenCalledWith(null, "old");
  expect(screen.queryByTestId("recovery-conflict-browser")).toBeNull();
});

it("waits for a failed conflict read to recover before offering to recreate a removed copy", async () => {
  jest.useFakeTimers();
  save.mockResolvedValueOnce({ conflict: null });
  const view = edit({ revision: "old" });
  rename("Local");
  view.rerender(editor({ readFailed: true, revision: "old" }));
  await act(() => jest.advanceTimersByTimeAsync(30000));
  expect(save).toHaveBeenCalledTimes(1);
  expect(showErrorToast).toHaveBeenCalledTimes(1);
  view.rerender(editor());
  expect(screen.getByTestId("recovery-conflict-browser")).toBeTruthy();
  fireEvent.click(screen.getByTestId("recovery-restore"));
  await act(() => jest.advanceTimersByTimeAsync(2500));
  expect(save).toHaveBeenLastCalledWith(expect.stringContaining("Local"), null);
});

function restoreOfflineCopy() {
  const original = { title: "Before", content };
  const first = new RecoverySession({ ...recovery, revision: "known" }, original);
  const close = first.subscribe(() => {});
  first.update({ title: "Offline", content });
  close();

  const session = new RecoverySession({ ...recovery, readFailed: true }, original);
  session.resolvePrompt(true);
  const unsubscribe = session.subscribe(() => {});
  return { session, original, unsubscribe };
}

it("discards a known copy when the connection returns during an upload", () => {
  const { session, original, unsubscribe } = restoreOfflineCopy();
  session.update({ ...original, title: "More edits" }, true);
  session.reconnect({ ...recovery, ...otherCopy("known") });
  session.discard();
  unsubscribe();

  expect(save).toHaveBeenCalledWith(null, "known");
  expect(localStorage.length).toBe(0);
});

it("discards the restored revision when only an upload remains on reconnect", () => {
  const { session, original, unsubscribe } = restoreOfflineCopy();
  session.update(original, true);
  session.reconnect({ ...recovery, ...otherCopy("known") });
  session.discard();
  unsubscribe();

  expect(save).toHaveBeenCalledWith(null, "known");
});

it("preserves a newer server revision when discarding during an upload", async () => {
  jest.useFakeTimers();
  save.mockResolvedValueOnce({ conflict: otherCopy("new") });
  const session = new RecoverySession({ ...recovery, revision: "old" }, { title: "Before", content });
  const unsubscribe = session.subscribe(() => {});
  session.update({ title: "Local", content }, true);
  await jest.advanceTimersByTimeAsync(2500);
  session.discard();
  unsubscribe();

  expect(save).toHaveBeenCalledTimes(1);
  expect(localStorage.length).toBe(0);
});

it("keeps the editor mounted when only the pending upload differs from the original", async () => {
  jest.useFakeTimers();
  const { session, original, unsubscribe } = restoreOfflineCopy();
  const withFile = (status: string) => ({
    ...original,
    content: { ...content, content: [...content.content, { type: "blob", attrs: { status, id: "file" } }] },
  });
  session.update(original);
  session.update(withFile("uploading"), true);
  session.reconnect({ ...recovery, ...otherCopy("known") });
  expect(session.prompt).toBeNull();

  session.update(withFile("uploaded"), false);
  await jest.advanceTimersByTimeAsync(2500);
  expect(save).toHaveBeenCalledWith(expect.stringContaining("uploaded"), "known");
  unsubscribe();
});

it("lets an upload finish before opening a conflict and keeps the completed attachment", async () => {
  jest.useFakeTimers();
  save.mockResolvedValueOnce({ conflict: otherCopy("new") });
  const session = new RecoverySession(recovery, { title: "Before", content });
  const unsubscribe = session.subscribe(() => {});
  const withFile = (status: string) => ({
    title: "Local",
    content: { type: "doc", content: [{ type: "blob", attrs: { status, id: "file" } }] },
  });
  session.update(withFile("uploading"), true);
  await jest.advanceTimersByTimeAsync(2500);
  expect(session.prompt).toBeNull();
  session.update(withFile("uploaded"), false);
  expect(session.resolvePrompt(true)).toEqual(withFile("uploaded"));
  await jest.advanceTimersByTimeAsync(2500);
  expect(save).toHaveBeenLastCalledWith(expect.stringContaining("uploaded"), "new");
  unsubscribe();
});

it("warns before leaving a conflict when the browser could not store the edits", async () => {
  jest.useFakeTimers();
  jest.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
    throw new Error("quota");
  });
  save.mockResolvedValueOnce({ conflict: otherCopy("new") });
  edit();
  rename("Only copy");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  expect(screen.getByTestId("recovery-conflict-browser")).toBeTruthy();
  const leave = new Event("beforeunload", { cancelable: true });
  window.dispatchEvent(leave);
  expect(leave.defaultPrevented).toBe(true);
});

it("discards only local edits when the other revision cannot be decoded", async () => {
  jest.useFakeTimers();
  save.mockResolvedValueOnce({ conflict: { snapshot: "unreadable", revision: "new" } });
  edit();
  rename("Local");
  await act(() => jest.advanceTimersByTimeAsync(2500));
  fireEvent.click(screen.getByTestId("recovery-discard"));
  expect(screen.getByDisplayValue("Before")).toBeTruthy();
  fireEvent.click(screen.getByTestId("cancel"));
  expect(save).toHaveBeenCalledTimes(1);
});

it("preserves the browser copy and its timestamp until the user chooses", async () => {
  jest.useFakeTimers();
  const first = edit();
  const editedAt = new Date().toISOString();
  rename("Abandoned");
  first.unmount();

  for (let visit = 0; visit < 2; visit++) {
    jest.setSystemTime(Date.now() + 86400000);
    const view = edit();
    expect(screen.getByRole("dialog").querySelector("time")?.dateTime).toBe(editedAt);
    await act(() => jest.advanceTimersByTimeAsync(3000));
    expect(save).not.toHaveBeenCalled();
    view.unmount();
  }

  edit();
  fireEvent.click(screen.getByTestId("recovery-discard"));
  expect(screen.getByDisplayValue("Before")).toBeTruthy();
  expect(localStorage.length).toBe(0);
  expect(save).not.toHaveBeenCalled();
});

it("offers an unfinished new document and lets the user start fresh", async () => {
  const snapshot = JSON.stringify({ base: "new", title: "Unfinished", content });
  render(
    <MemoryRouter>
      <NewDocumentPage
        {...shared}
        pageTitle="New"
        recovery={{ ...recovery, base: "new", snapshot, revision: "draft" }}
      />
    </MemoryRouter>,
  );
  expect(save).not.toHaveBeenCalled();
  await act(async () => {
    fireEvent.click(screen.getByTestId("recovery-discard"));
  });
  expect(screen.getByTestId("title")).toHaveProperty("value", "");
  expect(save).toHaveBeenCalledWith(null, "draft");
});
