import { areRichTextObjectsEqual } from "../RichContent/contentOps";
import { restoreRichTextSource } from "../RichContent/restoreSource";

const STORAGE_PREFIX = "operately:rich-text-draft:";
const DEFAULT_TTL_MS = 24 * 60 * 60 * 1000;

interface DraftPayload {
  content: any;
  baseContent: any;
  updatedAt: number;
}

export interface LocalDraftOptions {
  key?: string;
  enabled?: boolean;
  ttlMs?: number;
  rebaseOnSave?: boolean;
}

export function readLocalDraft(options: LocalDraftOptions | undefined, baseContent: any): any | null {
  const key = storageKey(options);
  if (!key) return null;

  const storage = getLocalStorage();
  if (!storage) return null;

  return readRestorableDraft(storage, key, baseContent, options?.ttlMs)?.content ?? null;
}

function readRestorableDraft(storage: Storage, key: string, baseContent: unknown, ttlMs = DEFAULT_TTL_MS) {
  const raw = safeRead(storage, key);
  if (!raw) return null;

  const payload = parsePayload(raw);
  if (!payload) {
    safeRemove(storage, key);
    return null;
  }

  if (Date.now() - payload.updatedAt > ttlMs) {
    safeRemove(storage, key);
    return null;
  }

  if (!contentEquals(payload.baseContent, baseContent)) {
    return null;
  }

  return { raw, content: restoreRichTextSource(payload.content) };
}

export function writeLocalDraft(options: LocalDraftOptions | undefined, content: any, baseContent: any): void {
  const key = storageKey(options);
  if (!key) return;

  const storage = getLocalStorage();
  if (!storage) return;

  if (isRichTextEmpty(content) || contentEquals(content, baseContent)) {
    safeRemove(storage, key);
    return;
  }

  safeWrite(storage, key, serializeDraft(content, baseContent));
}

export function hasLocalDraft(options: LocalDraftOptions | undefined, baseContent: any): boolean {
  return readLocalDraft(options, baseContent) !== null;
}

export function clearLocalDraft(options: LocalDraftOptions | undefined): void {
  const key = storageKey(options);
  if (!key) return;

  const storage = getLocalStorage();
  if (!storage) return;

  safeRemove(storage, key);
}

export function openLocalDraft(options: LocalDraftOptions, initialBase: unknown) {
  const key = storageKey(options);
  const storage = getLocalStorage();
  if (!key || !storage) return;

  const restored = readRestorableDraft(storage, key, initialBase, options.ttlMs);
  let ownedSnapshot = restored?.raw ?? null;
  let baseContent = initialBase;
  let latestContent: unknown;
  let editCount = 0;

  const clear = () => {
    if (safeRemove(storage, key)) ownedSnapshot = null;
  };

  const persist = (content: unknown) => {
    if (contentEquals(content, baseContent) || (!options.rebaseOnSave && isRichTextEmpty(content))) {
      if (safeRead(storage, key) === ownedSnapshot) clear();
      return;
    }

    const snapshot = serializeDraft(content, baseContent);
    if (safeWrite(storage, key, snapshot)) ownedSnapshot = snapshot;
  };

  const update = (content: unknown) => {
    latestContent = content;
    editCount++;
    persist(content);
  };

  const prepareSave = (submittedContent: unknown) => {
    const editsAtSubmit = editCount;

    return () => {
      if (options.rebaseOnSave) baseContent = submittedContent;
      // A different editor may have written to this key while the request was pending.
      if (safeRead(storage, key) !== ownedSnapshot) return;

      if (editCount === editsAtSubmit || contentEquals(latestContent, submittedContent)) {
        clear();
      } else {
        persist(latestContent);
      }
    };
  };

  return {
    restoredContent: restored?.content ?? null,
    update,
    clear,
    prepareSave,
  };
}

function serializeDraft(content: unknown, baseContent: unknown): string {
  return JSON.stringify({
    content: restoreRichTextSource(content),
    baseContent: normalizeEmptyContent(baseContent),
    updatedAt: Date.now(),
  } satisfies DraftPayload);
}

export function isRichTextEmpty(content: any): boolean {
  if (!content) return true;
  if (content === "") return true;

  if (typeof content === "string") {
    try {
      return isRichTextEmpty(JSON.parse(content));
    } catch {
      return content.trim() === "";
    }
  }

  if (content.type === "doc" && Array.isArray(content.content)) {
    return content.content.every(isRichTextEmpty);
  }

  if (content.type === "paragraph" && !content.content) {
    return true;
  }

  if (Array.isArray(content.content)) {
    return content.content.every(isRichTextEmpty);
  }

  if (typeof content.text === "string") {
    return content.text.trim() === "";
  }

  return false;
}

function storageKey(options: LocalDraftOptions | undefined): string | null {
  if (!options?.key || options.enabled === false) return null;

  return STORAGE_PREFIX + options.key;
}

function getLocalStorage(): Storage | null {
  if (typeof window === "undefined") return null;

  try {
    return window.localStorage;
  } catch {
    return null;
  }
}

function parsePayload(raw: string): DraftPayload | null {
  try {
    const payload = JSON.parse(raw);

    if (typeof payload?.updatedAt !== "number") return null;
    if (!("content" in payload)) return null;
    if (!("baseContent" in payload)) return null;

    return payload;
  } catch {
    return null;
  }
}

function contentEquals(left: any, right: any): boolean {
  return areRichTextObjectsEqual(normalizeEmptyContent(left), normalizeEmptyContent(right));
}

function normalizeEmptyContent(content: any): any {
  return isRichTextEmpty(content) ? null : restoreRichTextSource(content);
}

function safeRead(storage: Storage, key: string): string | null {
  try {
    return storage.getItem(key);
  } catch {
    return null;
  }
}

function safeWrite(storage: Storage, key: string, value: string): boolean {
  try {
    storage.setItem(key, value);
    return true;
  } catch {
    return false;
  }
}

function safeRemove(storage: Storage, key: string): boolean {
  try {
    storage.removeItem(key);
    return true;
  } catch {
    return false;
  }
}
