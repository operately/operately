/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import { downloadFile } from "./downloadFile";

const input = { fileUrl: "/blobs/file-1", fileName: "report.pdf" };
const originalFetch = global.fetch;
const originalCreateObjectURL = URL.createObjectURL;
const originalRevokeObjectURL = URL.revokeObjectURL;

let fetchMock: jest.Mock;
let click: jest.SpyInstance;

beforeEach(() => {
  fetchMock = jest.fn();
  global.fetch = fetchMock;
  URL.createObjectURL = jest.fn().mockReturnValue("blob:report");
  URL.revokeObjectURL = jest.fn();
  click = jest.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(() => {});
});

afterEach(() => {
  global.fetch = originalFetch;
  URL.createObjectURL = originalCreateObjectURL;
  URL.revokeObjectURL = originalRevokeObjectURL;
  click.mockRestore();
});

it("downloads a successful response with the requested filename and releases the object URL", async () => {
  const blob = new Blob(["file"]);
  fetchMock.mockResolvedValue({ ok: true, blob: async () => blob });

  await downloadFile(input);

  expect(fetchMock).toHaveBeenCalledWith(input.fileUrl);
  expect(URL.createObjectURL).toHaveBeenCalledWith(blob);
  expect(click).toHaveBeenCalledTimes(1);
  expect(click.mock.instances[0]).toMatchObject({ href: "blob:report", download: "report.pdf" });
  expect(URL.revokeObjectURL).toHaveBeenCalledWith("blob:report");
});

it("does not start a download when fetch rejects", async () => {
  fetchMock.mockRejectedValue(new TypeError("Failed to fetch"));

  await expect(downloadFile(input)).rejects.toThrow("Failed to fetch");

  expect(URL.createObjectURL).not.toHaveBeenCalled();
  expect(click).not.toHaveBeenCalled();
});

it("does not save an HTTP error response as a file", async () => {
  const readBody = jest.fn();
  fetchMock.mockResolvedValue({ ok: false, status: 403, blob: readBody });

  await expect(downloadFile(input)).rejects.toThrow("HTTP status 403");

  expect(readBody).not.toHaveBeenCalled();
  expect(URL.createObjectURL).not.toHaveBeenCalled();
  expect(click).not.toHaveBeenCalled();
});

it("does not start a download when reading the body fails", async () => {
  fetchMock.mockResolvedValue({ ok: true, blob: async () => Promise.reject(new Error("Body failed")) });

  await expect(downloadFile(input)).rejects.toThrow("Body failed");

  expect(URL.createObjectURL).not.toHaveBeenCalled();
  expect(click).not.toHaveBeenCalled();
});

it("releases the object URL when triggering the save fails", async () => {
  fetchMock.mockResolvedValue({ ok: true, blob: async () => new Blob(["file"]) });
  click.mockImplementation(() => {
    throw new Error("Save failed");
  });

  await expect(downloadFile(input)).rejects.toThrow("Save failed");

  expect(URL.revokeObjectURL).toHaveBeenCalledWith("blob:report");
});
