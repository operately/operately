import type { FormattedTimePreferences } from "../FormattedTime";
import type { DocumentEditPage } from "./types";

type Values = DocumentEditPage.Values;
type ServerCopy = { snapshot: string | null; revision: string | null; updatedAt: string | null };
type SaveResult = { revision: string | null } | { conflict: ServerCopy | null };

export interface DocumentRecovery extends ServerCopy {
  key: string;
  base: string;
  formattedTimePreferences: FormattedTimePreferences;
  readFailed?: boolean;
  storage?: Pick<Storage, "getItem" | "setItem" | "removeItem">;
  save: (snapshot: string | null, revision: string | null) => Promise<SaveResult>;
}

type RecoveryCopy = {
  base: string;
  values: Values;
  revision: string | null;
  updatedAt: string | null;
};

type RecoveryPrompt = {
  source: "browser" | "server";
  copy: RecoveryCopy;
  // Only private-copy conflicts have an alternative. A null copy is no longer available.
  otherCopy?: RecoveryCopy | null;
};

type Status = "idle" | "restored" | "saving" | "saved" | "local" | "failed";

function decode(raw: string | null, updatedAt?: string | null): RecoveryCopy | null {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw);
    if (typeof parsed?.title !== "string" || parsed.content?.type !== "doc" || !Array.isArray(parsed.content.content)) {
      return null;
    }
    const savedAt = updatedAt ?? parsed.updatedAt;
    return {
      base: parsed.base,
      updatedAt: typeof savedAt === "string" && Number.isFinite(Date.parse(savedAt)) ? savedAt : null,
      revision: typeof parsed.revision === "string" ? parsed.revision : null,
      values: { title: parsed.title, content: parsed.content },
    };
  } catch {
    return null;
  }
}

export class RecoverySession {
  prompt: RecoveryPrompt | null = null;
  private readonly key: string;
  private readonly originalSnapshot: string;
  private revision: string | null;
  private local: string | null = null;
  private latest: string;
  private editedAt: string | null = null;
  private pending: string | null | undefined;
  private saving = false;
  private uploading = false;
  private deferredRead?: DocumentRecovery;
  private storedLocally = false;
  private timer?: number;
  private status: Status = "idle";
  private listener?: () => void;

  constructor(
    private options: DocumentRecovery,
    private original: Values,
    private onPrompt?: (prompt: RecoveryPrompt) => void,
  ) {
    this.originalSnapshot = this.encode(original);
    this.latest = this.originalSnapshot;
    this.key = "operately:document-recovery:" + options.key;
    try {
      this.local = this.storage.getItem(this.key);
    } catch {
      // The server can still save when Firefox blocks browser storage.
    }

    const browser = decode(this.local);
    const server = decode(options.snapshot, options.updatedAt);
    this.revision = options.readFailed ? (browser?.revision ?? null) : options.revision;
    if (browser) {
      const changedElsewhere = !options.readFailed && browser.revision !== options.revision;
      this.prompt = { source: "browser", copy: browser, otherCopy: changedElsewhere ? server : undefined };
    } else if (server) {
      this.prompt = { source: "server", copy: server };
    }
  }

  private get storage() {
    return this.options.storage ?? window.localStorage;
  }

  get waitingForRead() {
    return this.options.readFailed === true;
  }

  // The editor may already contain work when the initial read or a conflict refresh finishes.
  reconnect(options: DocumentRecovery) {
    // Pending edits on the same revision can sync immediately. Otherwise a
    // recovery prompt could unmount the editor before the upload finishes.
    if (this.uploading && (!this.pending || this.revision !== options.revision)) {
      this.deferredRead = options;
      return;
    }

    const previousRevision = this.revision;
    this.options = options;
    this.revision = options.revision;
    const server = decode(options.snapshot, options.updatedAt);
    const browser = this.prompt?.copy ?? decode(this.pending ?? null, this.editedAt);
    if (server && !browser) {
      this.prompt = { source: "server", copy: server };
    } else if (browser && previousRevision !== options.revision) {
      this.prompt = { source: "browser", copy: browser, otherCopy: server };
    }

    if (this.prompt) {
      this.pending = undefined;
      this.onPrompt?.(this.prompt);
    } else if (this.pending) {
      this.queue(this.pending);
    }
  }

  subscribe = (listener: () => void) => {
    this.listener = listener;
    window.addEventListener("online", this.flush);
    window.addEventListener("pagehide", this.flush);
    if (this.pending && this.timer === undefined) this.queue(this.pending);
    return () => {
      this.listener = undefined;
      window.removeEventListener("online", this.flush);
      window.removeEventListener("pagehide", this.flush);
      window.clearTimeout(this.timer);
      this.timer = undefined;
      if (this.pending && !this.storedLocally) void this.flush();
    };
  };

  getStatus = () => this.status;

  private setStatus(status: Status) {
    this.status = status;
    this.listener?.();
  }

  private encode(values: Values) {
    // Tiptap nests inline uploads in paragraphs, lists and tables. Only omit
    // the temporary blob nodes, leaving the live editor and finished files intact.
    return JSON.stringify({ base: this.options.base, title: values.title, content: values.content }, (key, value) => {
      if (key !== "content" || !Array.isArray(value)) return value;
      return value.filter((node) => node?.type !== "blob" || node.attrs?.status !== "uploading");
    });
  }

  update(values: Values, uploading = false) {
    this.uploading = uploading;
    const snapshot = this.encode(values);
    if (snapshot !== this.latest) {
      this.latest = snapshot;
      this.editedAt = new Date().toISOString();
      if (snapshot === this.originalSnapshot) this.discard();
      else this.queue(snapshot);
    }

    if (!uploading && this.deferredRead) {
      this.reconnect(this.deferredRead);
      this.deferredRead = undefined;
    }
  }

  private writeLocal(snapshot: string | null) {
    try {
      // Another tab may have written a newer copy since this editor opened.
      if (this.storage.getItem(this.key) !== this.local) return false;
      if (snapshot === null) {
        this.storage.removeItem(this.key);
        this.local = null;
      } else {
        const raw = JSON.stringify({ ...JSON.parse(snapshot), revision: this.revision, updatedAt: this.editedAt });
        this.storage.setItem(this.key, raw);
        this.local = raw;
      }
      return true;
    } catch {
      return false;
    }
  }

  private queue(snapshot: string) {
    this.pending = snapshot;
    this.storedLocally = this.writeLocal(snapshot);
    if (this.waitingForRead) {
      this.setStatus(this.storedLocally ? "local" : "failed");
      return;
    }
    this.setStatus(this.storedLocally ? "saving" : "failed");
    // Throttle instead of resetting the timer on every keystroke.
    if (this.timer === undefined) this.timer = window.setTimeout(this.flush, 2000);
  }

  resolvePrompt(restore: boolean): Values | null {
    if (!this.prompt) return null;
    const { copy, source, otherCopy: alternative } = this.prompt;
    this.prompt = null;

    if (restore) {
      this.latest = this.encode(copy.values);
      this.editedAt = copy.updatedAt;
      if (this.latest === this.options.snapshot || (source === "server" && copy.base === this.options.base)) {
        this.writeLocal(null);
      } else if (alternative === undefined && copy.base === this.options.base) {
        // Resume the browser's pending autosave when the editor mounts.
        this.pending = this.latest;
      } else {
        this.queue(this.latest);
        return copy.values;
      }
      this.setStatus("restored");
      return copy.values;
    }

    if (alternative !== undefined) {
      // The first discard applies only to the browser copy. A server copy
      // from an older document version needs its own decision.
      this.writeLocal(null);
      if (!alternative) {
        // Later edits or cleanup must not target a revision we could not read.
        this.revision = null;
        this.latest = this.originalSnapshot;
        this.setStatus("idle");
        return this.original;
      }
      if (alternative.base !== this.options.base) {
        this.prompt = { source: "server", copy: alternative };
        return null;
      }
      this.latest = this.encode(alternative.values);
      this.setStatus("restored");
      return alternative.values;
    }
    this.latest = this.originalSnapshot;
    this.discard();
    return this.original;
  }

  submitted(values: Values) {
    if (this.latest === this.encode(values)) this.discard();
  }

  discard = () => {
    this.writeLocal(null);

    // Discard can use a completed read without waiting for the upload, but
    // only if the server still has the revision this editor was working on.
    if (this.deferredRead && this.deferredRead.revision === this.revision) {
      this.options = this.deferredRead;
      this.deferredRead = undefined;
    }

    if (this.waitingForRead || this.deferredRead) {
      this.pending = undefined;
      this.setStatus("idle");
      return;
    }
    this.pending = null;
    void this.flush();
  };

  private handleStaleRevision(snapshot: string | null, latest: ServerCopy | null) {
    // The user may have typed more or discarded the edits while the request was in flight.
    if (this.pending === undefined) this.pending = snapshot;
    if (this.pending === null) {
      // A discard only applies to the rejected revision. Never retry it against the new one.
      this.pending = undefined;
      this.setStatus("idle");
      return;
    }

    if (!latest) {
      this.options = { ...this.options, readFailed: true };
      this.setStatus(this.storedLocally ? "local" : "failed");
      return;
    }
    this.reconnect({ ...this.options, ...latest });
  }

  // Only one request can own the current revision, including final cleanup.
  private flush = async () => {
    window.clearTimeout(this.timer);
    this.timer = undefined;
    if (this.waitingForRead || this.deferredRead || this.prompt || this.saving || this.pending === undefined) return;

    const snapshot = this.pending;
    this.pending = undefined;
    if (snapshot === null && !this.revision) {
      this.setStatus("idle");
      return;
    }
    this.saving = true;
    try {
      const result = await this.options.save(snapshot, this.revision);
      if ("conflict" in result) {
        this.handleStaleRevision(snapshot, result.conflict);
        return;
      }
      this.revision = result.revision;
      if (this.pending === undefined) {
        this.writeLocal(null);
        this.setStatus(snapshot === null ? "idle" : "saved");
      } else if (this.pending) {
        this.storedLocally = this.writeLocal(this.pending);
      }
    } catch {
      if (this.pending === undefined) {
        this.pending = snapshot;
        this.setStatus(snapshot && this.storedLocally ? "local" : "failed");
        if (this.listener) this.timer = window.setTimeout(this.flush, 15000);
      }
    } finally {
      this.saving = false;
      if (this.pending === null && snapshot !== null) void this.flush();
      else if (this.timer === undefined && this.pending !== undefined && this.listener) void this.flush();
    }
  };
}
