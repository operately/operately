import { afterEach, describe, it, mock } from "node:test";
import * as assert from "node:assert";
import axios, { AxiosRequestConfig } from "axios";
import { uploadToSignedUrl } from "../../core/uploads/signed-url";

const originalFormDataDescriptor = Object.getOwnPropertyDescriptor(globalThis, "FormData");
const originalBlobDescriptor = Object.getOwnPropertyDescriptor(globalThis, "Blob");
const originalAxiosPut = axios.put;
const originalE2EUserAgent = process.env.OPERATELY_E2E_USER_AGENT;

function restoreGlobal(name: "FormData" | "Blob", descriptor: PropertyDescriptor | undefined) {
  if (descriptor) {
    Object.defineProperty(globalThis, name, descriptor);
  } else {
    delete (globalThis as Record<string, unknown>)[name];
  }
}

afterEach(() => {
  mock.restoreAll();
  if (originalE2EUserAgent === undefined) {
    delete process.env.OPERATELY_E2E_USER_AGENT;
  } else {
    process.env.OPERATELY_E2E_USER_AGENT = originalE2EUserAgent;
  }
  restoreGlobal("FormData", originalFormDataDescriptor);
  restoreGlobal("Blob", originalBlobDescriptor);
  axios.put = originalAxiosPut;
});

describe("uploadToSignedUrl", () => {
  it("forwards the sandbox user agent for local multipart uploads", async () => {
    process.env.OPERATELY_E2E_USER_AGENT = "sandbox-owner";
    const put = mock.method(axios, "put", async (_url: string, _body: unknown, config?: AxiosRequestConfig) => {
      assert.equal(config?.headers?.["User-Agent"], "sandbox-owner");
      return {};
    });

    await uploadToSignedUrl({
      filePath: "./avatar.png",
      fileBytes: Buffer.from("avatar-bytes"),
      signedUploadUrl: "http://localhost:4002/media/avatar.png",
      uploadStrategy: "multipart",
      contentType: "image/png",
      timeoutMs: 30_000,
    });

    assert.equal(put.mock.callCount(), 1);
  });

  it("fails fast when multipart upload globals are unavailable", async () => {
    Object.defineProperty(globalThis, "FormData", {
      configurable: true,
      writable: true,
      value: undefined,
    });

    Object.defineProperty(globalThis, "Blob", {
      configurable: true,
      writable: true,
      value: undefined,
    });

    let called = false;
    axios.put = (async () => {
      called = true;
      return {} as any;
    }) as typeof axios.put;

    await assert.rejects(
      uploadToSignedUrl({
        filePath: "./avatar.png",
        fileBytes: Buffer.from("avatar-bytes"),
        signedUploadUrl: "https://uploads.example.com/avatar.png",
        uploadStrategy: "multipart",
        contentType: "image/png",
        timeoutMs: 30_000,
      }),
      (error: unknown) => {
        assert.ok(error instanceof Error);
        assert.equal(error.message, "Multipart upload requires Node.js 18+ with global FormData and Blob support.");
        return true;
      },
    );

    assert.equal(called, false);
  });
});
