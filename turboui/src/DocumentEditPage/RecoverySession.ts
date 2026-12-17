import type { DocumentEditPage } from "./types";

type Values = DocumentEditPage.Values;
export interface DocumentRecovery {
  key: string;
  base: string;
  snapshot: string | null;
  revision: string | null;
  save: (snapshot: string | null, revision: string | null) => Promise<string | null>;
}

type Status = "idle" | "restored" | "saving" | "saved" | "local" | "failed";

function decode(raw: string | null) {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw);
    if (typeof parsed?.title !== "string" || parsed.content?.type !== "doc" || !Array.isArray(parsed.content.content)) {
      return null;
    }
    return { base: parsed.base, revision: parsed.revision, values: { title: parsed.title, content: parsed.content } };
  } catch {
    return null;
  }
}

export class RecoverySession {
  readonly initial: Values;
  readonly conflict: Values | null;
  private readonly key: string;
  private readonly serverAlternative: Values | null;
  private readonly originalSnapshot: string;
  private revision: string | null;
  private local: string | null = null;
  private latest: string;
  private pending: string | null | undefined;
  private saving = false;
  private storedLocally = false;
  private timer?: number;
  private status: Status = "idle";
  private listener?: () => void;

  constructor(
    private options: DocumentRecovery,
    original: Values,
  ) {
    this.originalSnapshot = this.encode(original);
    this.key = "operately:document-recovery:" + options.key;
    this.revision = options.revision;
    try {
      this.local = window.localStorage.getItem(this.key);
    } catch {
      // The server can still save when Firefox blocks browser storage.
    }

    const browserCopy = decode(this.local);
    const recovered = browserCopy ?? decode(options.snapshot);
    const newerServerCopy = browserCopy && options.revision && browserCopy.revision !== options.revision;
    const server = decode(options.snapshot);
    this.serverAlternative = newerServerCopy && server?.base === options.base ? (server?.values ?? null) : null;
    this.conflict = recovered && (recovered.base !== options.base || newerServerCopy) ? recovered.values : null;
    this.initial = recovered && !this.conflict ? recovered.values : original;
    this.latest = this.encode(this.initial);
    if (recovered) this.status = "restored";
  }

  subscribe = (listener: () => void) => {
    this.listener = listener;
    window.addEventListener("online", this.flush);
    window.addEventListener("pagehide", this.flush);
    if (!this.conflict && decode(this.local) && this.latest !== this.options.snapshot) {
      this.queue(this.latest);
    }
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
    return JSON.stringify({ base: this.options.base, title: values.title, content: values.content });
  }

  update(values: Values) {
    const snapshot = this.encode(values);
    if (snapshot === this.latest) return;
    this.latest = snapshot;
    if (snapshot === this.originalSnapshot) {
      this.discard();
      return;
    }
    this.queue(snapshot);
  }

  private writeLocal(snapshot: string | null) {
    try {
      // Another tab may have written a newer copy since this editor opened.
      if (window.localStorage.getItem(this.key) !== this.local) return false;
      if (snapshot === null) {
        window.localStorage.removeItem(this.key);
        this.local = null;
      } else {
        const raw = JSON.stringify({ ...JSON.parse(snapshot), revision: this.revision });
        window.localStorage.setItem(this.key, raw);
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
    this.setStatus(this.storedLocally ? "saving" : "failed");
    // Throttle instead of resetting the timer on every keystroke.
    if (this.timer === undefined) this.timer = window.setTimeout(this.flush, 2000);
  }

  dismissConflict() {
    // Discarding an offline copy must not delete a newer copy from another device.
    if (this.serverAlternative) {
      this.writeLocal(null);
      this.latest = this.encode(this.serverAlternative);
      return this.serverAlternative;
    }
    this.discard();
    return null;
  }

  submitted(values: Values) {
    if (this.latest === this.encode(values)) this.discard();
  }

  discard = () => {
    this.writeLocal(null);
    this.pending = null;
    void this.flush();
  };

  // Only one request can own the current revision, including final cleanup.
  private flush = async () => {
    window.clearTimeout(this.timer);
    this.timer = undefined;
    if (this.saving || this.pending === undefined) return;

    const snapshot = this.pending;
    this.pending = undefined;
    if (snapshot === null && !this.revision) {
      this.setStatus("idle");
      return;
    }
    this.saving = true;
    try {
      this.revision = await this.options.save(snapshot, this.revision);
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
