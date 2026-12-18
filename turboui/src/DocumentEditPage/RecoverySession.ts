import type { DocumentEditPage } from "./types";

type Values = DocumentEditPage.Values;
type ServerCopy = { snapshot: string | null; revision: string | null };
type SaveResult = { revision: string | null } | { conflict: ServerCopy | null };

export interface DocumentRecovery extends ServerCopy {
  key: string;
  base: string;
  readFailed?: boolean;
  storage?: Pick<Storage, "getItem" | "setItem" | "removeItem">;
  save: (snapshot: string | null, revision: string | null) => Promise<SaveResult>;
}

type Conflict = {
  source: "browser" | "server";
  values: Values;
  // Only private-copy conflicts have an alternative. A null copy is no longer available.
  otherCopy?: ReturnType<typeof decode>;
};

type Status = "idle" | "restored" | "saving" | "saved" | "local" | "failed";

function decode(raw: string | null) {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw);
    if (typeof parsed?.title !== "string" || parsed.content?.type !== "doc" || !Array.isArray(parsed.content.content)) {
      return null;
    }
    return {
      base: parsed.base,
      revision: typeof parsed.revision === "string" ? parsed.revision : null,
      values: { title: parsed.title, content: parsed.content },
    };
  } catch {
    return null;
  }
}

export class RecoverySession {
  readonly initial: Values;
  conflict: Conflict | null = null;
  private readonly key: string;
  private readonly originalSnapshot: string;
  private revision: string | null;
  private local: string | null = null;
  private latest: string;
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
    private onConflict?: (conflict: Conflict) => void,
  ) {
    this.originalSnapshot = this.encode(original);
    this.key = "operately:document-recovery:" + options.key;
    try {
      this.local = this.storage.getItem(this.key);
    } catch {
      // The server can still save when Firefox blocks browser storage.
    }

    const browser = decode(this.local);
    const server = decode(options.snapshot);
    this.revision = options.readFailed ? (browser?.revision ?? null) : options.revision;
    const recovered = browser ?? server;
    if (browser && !options.readFailed && browser.revision !== options.revision) {
      this.conflict = { source: "browser", values: browser.values, otherCopy: server };
    } else if (recovered && recovered.base !== options.base) {
      this.conflict = { source: browser ? "browser" : "server", values: recovered.values };
    }
    this.initial = recovered && !this.conflict ? recovered.values : original;
    this.latest = this.encode(this.initial);
    if (recovered && !this.conflict) this.status = "restored";
    if (browser && !this.conflict && this.latest !== options.snapshot) this.pending = this.latest;
  }

  private get storage() {
    return this.options.storage ?? window.localStorage;
  }

  get waitingForRead() {
    return this.options.readFailed === true;
  }

  // The editor may already contain work when the initial read or a conflict refresh finishes.
  reconnect(options: DocumentRecovery) {
    // The prompt unmounts the editor. Let it finish adding any attachments first.
    if (this.uploading) {
      this.deferredRead = options;
      return;
    }

    const previousRevision = this.revision;
    this.options = options;
    this.revision = options.revision;
    const server = decode(options.snapshot);
    const browser = this.conflict?.values ?? decode(this.pending ?? null)?.values;
    if (server && !browser) {
      this.conflict = { source: "server", values: server.values };
    } else if (browser && previousRevision !== options.revision) {
      this.conflict = { source: "browser", values: browser, otherCopy: server };
    }

    if (this.conflict) {
      this.pending = undefined;
      this.onConflict?.(this.conflict);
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
        const raw = JSON.stringify({ ...JSON.parse(snapshot), revision: this.revision });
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

  resolveConflict(restore: boolean): Values | null {
    const conflict = this.conflict;
    if (!conflict) return null;
    const alternative = conflict.otherCopy;
    this.conflict = null;

    if (restore) {
      this.latest = this.encode(conflict.values);
      if (this.latest === this.options.snapshot) {
        this.writeLocal(null);
        this.setStatus("restored");
      } else {
        this.queue(this.latest);
      }
      return conflict.values;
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
        this.conflict = { source: "server", values: alternative.values };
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
    if (this.waitingForRead) {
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
    if (this.waitingForRead || this.deferredRead || this.conflict || this.saving || this.pending === undefined) return;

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
