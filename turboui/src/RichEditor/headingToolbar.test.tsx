import React from "react";
import { fireEvent, render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";
import userEvent from "@testing-library/user-event";
import { Editor, useEditor } from ".";

beforeAll(() => {
  Range.prototype.getClientRects = () => document.createElement("div").getClientRects();
  Range.prototype.getBoundingClientRect = () => document.createElement("div").getBoundingClientRect();
});

function TestEditor({ compact }: { compact: boolean }) {
  const editor = useEditor({
    content: "<p>Section title</p>",
    handlers: {
      resolveResourceLinks: null,
      mentionedPersonLookup: async () => null,
      uploadFile: async () => ({ id: "file", url: "https://example.com/file" }),
    },
  });
  return <Editor editor={editor} compactToolbar={compact} />;
}

describe.each([false, true])("heading toolbar (compact: %s)", (compact) => {
  const optionRole = compact ? "button" : "menuitem";
  const openOptions = () =>
    userEvent.click(screen.getByRole("button", { name: compact ? "More formatting options" : "Heading" }));

  it("offers H2, H3, and H4 without H1", async () => {
    render(<TestEditor compact={compact} />);
    await openOptions();
    expect(screen.queryByRole(optionRole, { name: "Heading 1" })).not.toBeInTheDocument();
    for (const level of [2, 3, 4]) {
      expect(screen.getByRole(optionRole, { name: `Heading ${level}` })).toBeVisible();
    }
  });

  it.each([2, 3, 4])("toggles H%i and returns to a paragraph", async (level) => {
    render(<TestEditor compact={compact} />);
    const option = () => screen.getByRole(optionRole, { name: `Heading ${level}` });
    await openOptions();
    fireEvent.click(option());
    expect(await screen.findByRole("heading", { level })).toHaveTextContent("Section title");

    if (!compact) await openOptions();
    expect(option()).toHaveClass("bg-toggle-active");
    fireEvent.click(option());
    expect(screen.queryByRole("heading")).not.toBeInTheDocument();
    expect(screen.getByText("Section title").tagName).toBe("P");
  });
});
