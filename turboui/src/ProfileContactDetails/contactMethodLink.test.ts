import { contactMethodLink } from "./contactMethodLink";

it("links phone numbers, email addresses, contact handles, and web URLs", () => {
  expect(contactMethodLink({ type: "phone", value: "+1 (202) 555-0147" })).toBe("tel:+12025550147");
  expect(contactMethodLink({ type: "email", value: "alex+team@example.com" })).toBe("mailto:alex%2Bteam@example.com");
  expect(contactMethodLink({ type: "telegram", value: "@alex_team" })).toBe("https://t.me/alex_team");
  expect(contactMethodLink({ type: "other", value: "https://example.com/contact" })).toBe(
    "https://example.com/contact",
  );
});

it("leaves unsupported schemes and email header injection unlinked", () => {
  expect(contactMethodLink({ type: "other", value: "javascript:alert(1)" })).toBeNull();
  expect(contactMethodLink({ type: "slack", value: "//example.com" })).toBeNull();
  expect(contactMethodLink({ type: "email", value: "alex@example.com?bcc=someone@example.com" })).toBeNull();
});
