import { downloadFile } from "./downloadFile";

test("starts an attachment download with the requested filename and existing URL parameters", () => {
  const anchor = { href: "", download: "", click: jest.fn(), remove: jest.fn() };
  const appendChild = jest.fn();
  const fetch = jest.fn();
  const createObjectURL = jest.fn();
  const globals = ["window", "document", "fetch"].map(
    (name) => [name, Object.getOwnPropertyDescriptor(globalThis, name)] as const,
  );
  const originalCreateObjectURL = URL.createObjectURL;

  Object.defineProperty(globalThis, "window", {
    configurable: true,
    value: { location: { href: "https://app.example.com/files" } },
  });
  Object.defineProperty(globalThis, "document", {
    configurable: true,
    value: { createElement: jest.fn(() => anchor), body: { appendChild } },
  });
  Object.defineProperty(globalThis, "fetch", { configurable: true, value: fetch });
  URL.createObjectURL = createObjectURL;

  try {
    downloadFile("/blobs/123?source=files&disposition=inline", 'Renamed vidéo "final".mp4');

    expect(appendChild).toHaveBeenCalledWith(anchor);
    expect(anchor.click).toHaveBeenCalledTimes(1);
    expect(anchor.remove).toHaveBeenCalledTimes(1);
    expect(anchor.download).toBe("");
    const url = new URL(anchor.href);
    expect(url.pathname).toBe("/blobs/123");
    expect(url.searchParams.get("source")).toBe("files");
    expect(url.searchParams.get("disposition")).toBe("attachment");
    expect(url.searchParams.get("filename")).toBe('Renamed vidéo "final".mp4');
    expect(fetch).not.toHaveBeenCalled();
    expect(createObjectURL).not.toHaveBeenCalled();
  } finally {
    for (const [name, descriptor] of globals) {
      if (descriptor) Object.defineProperty(globalThis, name, descriptor);
      else Reflect.deleteProperty(globalThis, name);
    }
    URL.createObjectURL = originalCreateObjectURL;
  }
});
