"use client";

/**
 * Saves made with no signal. A save is a server action: a POST with a
 * `next-action` header. When one can't reach the server, the fetch watch in
 * data-sync.tsx notes the request here; the screen that made the save then
 * calls `keepForLater`, which stores it on this phone (IndexedDB). `flush`
 * sends the stored saves, oldest first, once there's a connection again: when
 * the app opens, when the phone comes back online, and every so often.
 *
 * Only screens that opt in queue their saves (most do, through useMutation and
 * useFormAction). Things that need an answer straight away, like the PIN,
 * payments or deleting the account, never queue.
 *
 * A save is the exact request the app would have sent, so it can't be read or
 * changed here. If the app was updated in between and the server no longer
 * knows that save, it's dropped and counted in `lost`.
 */

type Body = string | [string, string | Blob][];
type Saved = { id?: number; url: string; headers: [string, string][]; body: Body; at: number };

const DB = "pos-outbox";
const STORE = "saves";

// ---------------------------------------------------------------- failed requests (in memory)

type Failed = { req: Omit<Saved, "id">; startedAt: number };
let failed: Failed[] = [];

/** Called by the fetch watch when a save couldn't reach the server. */
export function noteFailedSave(input: RequestInfo | URL, init: RequestInit, startedAt: number) {
  const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
  const headers: [string, string][] = [];
  new Headers(init.headers).forEach((v, k) => headers.push([k, v]));
  let body: Body;
  if (typeof init.body === "string") body = init.body;
  else if (init.body instanceof FormData) body = [...init.body.entries()].map(([k, v]) => [k, v] as [string, string | Blob]);
  else if (init.body instanceof URLSearchParams) body = init.body.toString();
  else return; // nothing else is used for saves
  failed.push({ req: { url, headers, body, at: Date.now() }, startedAt });
  // Forget ones nobody asked for within a minute (a screen that doesn't queue).
  failed = failed.filter((f) => Date.now() - f.startedAt < 60_000);
}

/** The first failed save started at or after `since`, taken off the list. */
function takeFailed(since: number) {
  const i = failed.findIndex((f) => f.startedAt >= since);
  return i < 0 ? null : failed.splice(i, 1)[0].req;
}

/** True when this error means the save never reached the server (no signal, or a dropped connection). */
export function isNetworkError(e: unknown) {
  return e instanceof TypeError || (typeof navigator !== "undefined" && !navigator.onLine);
}

// ---------------------------------------------------------------- storage

function open(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB, 1);
    req.onupgradeneeded = () => req.result.createObjectStore(STORE, { keyPath: "id", autoIncrement: true });
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

async function tx<T>(mode: IDBTransactionMode, fn: (s: IDBObjectStore) => IDBRequest<T>): Promise<T> {
  const db = await open();
  return new Promise<T>((resolve, reject) => {
    const t = db.transaction(STORE, mode);
    const r = fn(t.objectStore(STORE));
    t.oncomplete = () => {
      db.close();
      resolve(r.result);
    };
    t.onerror = t.onabort = () => {
      db.close();
      reject(t.error);
    };
  });
}

// ---------------------------------------------------------------- waiting count (for the offline banner)

let waiting = 0;
const listeners = new Set<() => void>();
const setWaiting = (n: number) => {
  waiting = n;
  listeners.forEach((f) => f());
};
export const outboxCount = {
  subscribe(cb: () => void) {
    listeners.add(cb);
    return () => void listeners.delete(cb);
  },
  get: () => waiting,
};
export async function refreshCount() {
  try {
    setWaiting(await tx("readonly", (s) => s.count()));
  } catch {
    /* no IndexedDB (private mode): nothing can be waiting */
  }
}

// ---------------------------------------------------------------- queue and send

/**
 * After a save failed with no signal: keep it on this phone to send later.
 * `since` is when the screen started the save. True if it was kept.
 */
export async function keepForLater(since: number): Promise<boolean> {
  // The fetch watch notes the failure just before the error reaches the screen.
  const req = takeFailed(since);
  if (!req) return false;
  try {
    await tx("readwrite", (s) => s.add(req));
    await refreshCount();
    return true;
  } catch {
    return false;
  }
}

let flushing: Promise<FlushResult> | null = null;
export type FlushResult = { sent: number; lost: number };

/** Sends every stored save, oldest first. Stops at the first one that still can't get through. */
export function flush(send: typeof fetch): Promise<FlushResult> {
  if (flushing) return flushing;
  flushing = (async () => {
    const result = { sent: 0, lost: 0 };
    if (typeof indexedDB === "undefined" || !navigator.onLine) return result;
    let items: Saved[];
    try {
      items = await tx("readonly", (s) => s.getAll() as IDBRequest<Saved[]>);
    } catch {
      return result;
    }
    for (const item of items) {
      let body: BodyInit;
      if (typeof item.body === "string") body = item.body;
      else {
        const fd = new FormData();
        for (const [k, v] of item.body) fd.append(k, v);
        body = fd;
      }
      let res: Response;
      try {
        res = await send(item.url, { method: "POST", headers: item.headers, body, credentials: "same-origin" });
      } catch {
        break; // still no signal: try again later, in the same order
      }
      // A server error: leave it (and everything after it) for the next try.
      if (res.status >= 500) break;
      // Answered: done with it. Refused (for example the app was updated and
      // the server no longer knows this save) counts as lost.
      if (!res.ok || res.headers.get("x-nextjs-action-not-found")) result.lost++;
      else result.sent++;
      await tx("readwrite", (s) => s.delete(item.id!)).catch(() => undefined);
    }
    await refreshCount();
    return result;
  })().finally(() => {
    flushing = null;
  });
  return flushing;
}

export const OFFLINE_SAVED = "Saved on this phone. It'll sync when you're back online.";
