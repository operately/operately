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

it.each(["Alex-Dev", "7", "a".repeat(39)])("links the GitHub username %s as saved", (value) => {
  expect(contactMethodLink({ type: "github", value })).toBe(`https://github.com/${value}`);
});

it.each([
  "",
  "https://github.com/Alex-Dev",
  "Alex/Dev",
  "Alex?tab=repositories",
  "Alex#repos",
  "Alex--Dev",
  "-Alex",
  "Alex-",
  "Alex_Dev",
  "Álex",
  "Alex\n",
  "a".repeat(40),
])("leaves the invalid GitHub username %j unlinked", (value) => {
  expect(contactMethodLink({ type: "github", value })).toBeNull();
});

it.each([
  ["linkedin", "https://LINKEDIN.COM/in/alex?trk=public_profile"],
  ["linkedin", "https://uk.linkedin.com/in/alex"],
  ["x", "https://X.COM/alex"],
  ["x", "http://www.x.com/alex"],
  ["x", "https://twitter.com/alex"],
  ["x", "https://www.TWITTER.COM/alex?lang=en"],
] as const)("links a %s profile to %s", (type, value) => {
  expect(contactMethodLink({ type, value: `  ${value}  ` })).toBe(value);
});

it.each([
  ["linkedin", "linkedin.com/in/alex"],
  ["linkedin", "https:///linkedin.com/in/alex"],
  ["linkedin", "https://linkedin.com/in/al ex"],
  ["linkedin", "https://linkedin.com/in/alex%ZZ"],
  ["linkedin", "https://linkedin.com:99999/in/alex"],
  ["linkedin", "https://linkedin.com.evil.example/in/alex"],
  ["linkedin", "https://notlinkedin.com/in/alex"],
  ["linkedin", "https://jobs..linkedin.com/in/alex"],
  ["linkedin", "ftp://linkedin.com/in/alex"],
  ["linkedin", "https://linkedin.com?trk=public_profile"],
  ["linkedin", "https://linkedin.com/in/%2E%2E"],
  ["x", "https://x.com/"],
  ["x", "https://api.x.com/alex"],
  ["x", "https://linkedin.com/in/alex"],
  ["x", "https://user:password@twitter.com/alex"],
  ["x", "https://@x.com/alex"],
  ["x", `https://x.com/${"a".repeat(2048)}`],
] as const)("leaves an invalid %s profile URL unlinked (%j)", (type, value) => {
  expect(contactMethodLink({ type, value })).toBeNull();
});
