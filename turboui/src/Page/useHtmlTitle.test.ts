import { renderHook } from "@testing-library/react";
import { useHtmlTitle } from "./useHtmlTitle";

test("keeps a multipart browser title stable across page renders", () => {
  const title = ["Edit", "Launch date", "Product"];
  const { rerender } = renderHook(() => useHtmlTitle(title));

  rerender();

  expect(title).toEqual(["Edit", "Launch date", "Product"]);
  expect(document.title).toBe("Edit · Launch date · Product · Operately");
});
