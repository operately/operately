import { TextDecoder, TextEncoder } from "util";
import "./src/i18n";

Object.assign(global, { TextDecoder, TextEncoder });

// jsdom lacks range geometry, which ProseMirror uses to scroll the selection into view.
Range.prototype.getClientRects ??= () => document.body.getClientRects();
Range.prototype.getBoundingClientRect ??= () => document.body.getBoundingClientRect();

// jsdom does not implement ResizeObserver, which some layout-aware components
// (e.g. the Page shell) rely on. Provide a no-op polyfill for the test env.
if (typeof (global as any).ResizeObserver === "undefined") {
  (global as any).ResizeObserver = class {
    observe() {}
    unobserve() {}
    disconnect() {}
  };
}
