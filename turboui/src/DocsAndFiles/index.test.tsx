import * as React from "react";
import { render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";
import { MemoryRouter } from "react-router";

import { defaultFormattedTimePreferences } from "../FormattedTime";
import { DocsAndFilesDraftPrompt, DocsAndFilesTab } from ".";
import { i18n, setupTestCatalog } from "../../test/i18n";

setupTestCatalog();

describe("DocsAndFilesTab", () => {
  test("uses the catalog for an empty folder and substituted Portuguese copy", async () => {
    await i18n.changeLanguage("pt-BR");
    const { rerender } = render(
      <MemoryRouter>
        <DocsAndFilesTab title="Docs & Files" items={[]} emptyStateKind="folder" />
      </MemoryRouter>,
    );
    expect(screen.getByText("Esta pasta está vazia. Clique em 'Adicionar' para enviar seu primeiro arquivo.")).toBeInTheDocument();
    i18n.addResourceBundle(
      "pt-BR",
      "translation",
      { "This folder is empty. Click 'Add' to upload your first file.": "Expanded translated folder empty state" },
      true,
      true,
    );
    rerender(
      <MemoryRouter>
        <DocsAndFilesTab title="Docs & Files" items={[]} emptyStateKind="folder" />
      </MemoryRouter>,
    );
    expect(screen.getByText("Expanded translated folder empty state")).toBeInTheDocument();
  });

  test("renders compact author and update metadata for a document", () => {
    render(
      <MemoryRouter>
        <DocsAndFilesTab
          title="Documents & Files"
          formattedTimePreferences={defaultFormattedTimePreferences}
          items={[
            {
              id: "document-1",
              name: "Quarterly plan",
              type: "document",
              link: "/documents/document-1",
              updatedAt: "2026-08-26T12:00:00Z",
              author: {
                id: "person-1",
                fullName: "Alice Example",
                avatarUrl: null,
              },
              details: ["Plan summary"],
            },
          ]}
        />
      </MemoryRouter>,
    );

    expect(screen.getByText("Alice E.")).toBeInTheDocument();
    expect(screen.getByTitle("Alice Example")).toBeInTheDocument();
    expect(document.querySelector('[data-test-id="resource-hub-node-updated-at"]')).toHaveTextContent("Updated");
    expect(screen.getByText("DOC")).toBeInTheDocument();
    expect(screen.getByText("Plan summary")).not.toHaveClass("hidden");
    expect(screen.getByText("Plan summary")).toHaveClass("basis-full");
  });

  test("shows a still image for a video with a thumbnail", () => {
    render(
      <MemoryRouter>
        <DocsAndFilesTab
          title="Docs & Files"
          items={[
            {
              id: "video-1",
              name: "Launch demo.webm",
              type: "file",
              link: "/files/video-1",
              fileKind: "video",
              thumbnail: { url: "/blobs/preview.jpg", alt: "Launch demo.webm", width: 100, height: 56 },
            },
          ]}
        />
      </MemoryRouter>,
    );

    expect(screen.getByRole("img", { name: "Launch demo.webm" })).toHaveAttribute("src", "/blobs/preview.jpg");
  });
});

describe("DocsAndFilesDraftPrompt", () => {
  test.each([0, 1, 3])("shows the expected draft label and list destination for %i drafts", (count) => {
    const { container } = render(
      <MemoryRouter>
        <DocsAndFilesDraftPrompt prompt={{ count, link: "/drafts" }} />
      </MemoryRouter>,
    );
    if (count === 0) {
      expect(container).toBeEmptyDOMElement();
    } else {
      const link = screen.getByRole("link");
      expect(link).toHaveAttribute("href", "/drafts");
      expect(link).toHaveAccessibleName(`Your drafts (${count})`);
    }
  });
});
