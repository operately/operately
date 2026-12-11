import { desktopDestination, desktopLinkUrl, shouldOpenOnEntry } from "./index";

const origin = "https://app.operately.com";
const destination = "/company/tasks/example?tab=activity&search=one%20two&taskId=selected#comment-123";

test("builds the same handoff for any Operately page, without changing its path, query, or fragment", () => {
  for (const page of [destination, "/company/work-map", "/public/documents/shared"]) {
    const handoff = desktopLinkUrl(origin, page);
    expect(handoff).toMatch(/^operately:\/\/open\?/);
    const { searchParams } = new URL(handoff ?? "");
    expect(searchParams.get("origin")).toBe(origin);
    expect(searchParams.get("destination")).toBe(page);
  }
});

test("carries encrypted notification metadata separately from the original destination", () => {
  const link = destination.replace("#comment-123", "&desktop_recipient=sealed-token#comment-123");
  const fallback = "/log_in?redirect_to=" + encodeURIComponent(link);

  expect(desktopDestination(fallback)).toEqual({ path: destination, recipient: "sealed-token" });
  expect(new URL(desktopLinkUrl(origin, link) ?? "").searchParams.get("recipient")).toBe("sealed-token");
});

test.each([
  "/desktop/finish",
  "/api/v2",
  "/accounts/log_out",
  "//another.example/path",
  "/log_in?redirect_to=https://outside.example",
])("keeps %s in the browser", (path) => expect(desktopLinkUrl(origin, path)).toBeNull());

test("only auto-opens on a fresh entry from outside the current origin", () => {
  expect(shouldOpenOnEntry("https://mail.google.com/", origin, "navigate")).toBe(true);
  expect(shouldOpenOnEntry("https://example.com/post", origin, "navigate")).toBe(true);
  expect(shouldOpenOnEntry("", origin, "navigate")).toBe(true);
  expect(shouldOpenOnEntry(origin + "/company", origin, "navigate")).toBe(false);
  expect(shouldOpenOnEntry("", origin, "reload")).toBe(false);
  expect(shouldOpenOnEntry("", origin, "back_forward")).toBe(false);
});
