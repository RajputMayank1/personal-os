"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { CornerDownLeft, FolderPlus, Inbox, Search, StickyNote, Timer, X, Zap } from "lucide-react";
import { NAV } from "./nav-items";
import { cn } from "./ui";
import { toast } from "./toast";
import { syncNow } from "./data-sync";
import { searchEverything, type SearchHit } from "@/features/search/actions";
import { saveCapture } from "@/features/capture/actions";
import { describeCapture, parseCapture, type Capture } from "@/lib/capture/parse";
import { formatMoney } from "@/lib/calc/finance";
import { visibleHrefs } from "@/lib/modules";
import type { HabitRef } from "@/lib/quicklog/parse";
import { OFFLINE_SAVED, isNetworkError, keepForLater } from "@/lib/outbox";

type Row = { key: string; title: string; sub?: string; href: string; group: string; Icon?: typeof Search; capture?: Capture };

const ACTIONS: Row[] = [
  { key: "a-note", title: "New note", href: "/notes?new=1", group: "Actions", Icon: StickyNote },
  { key: "a-project", title: "New project", href: "/projects?new=1", group: "Actions", Icon: FolderPlus },
  { key: "a-inbox", title: "Open inbox", href: "/tasks", group: "Actions", Icon: Inbox },
  { key: "a-meditate", title: "Start meditating", href: "/timelog?start=Meditation", group: "Actions", Icon: Timer },
];

/** "g" then a letter jumps to a page, like Gmail and Linear. */
export const JUMPS: Record<string, string> = { t: "/", i: "/tasks", h: "/habits", m: "/money", p: "/projects", n: "/notes", f: "/focus", g: "/goals", j: "/journal", e: "/health", s: "/settings", c: "/coach" };

/** Opens the palette from anywhere: ⌘K / Ctrl+K, or "/" or "c" when not typing; "g" + a letter jumps to a page. */
function useHotkey(open: () => void, hidden: readonly string[]) {
  const router = useRouter();
  useEffect(() => {
    let g = 0;
    const onKey = (e: KeyboardEvent) => {
      const typing = e.target instanceof HTMLElement && (e.target.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(e.target.tagName));
      if (e.key === "k" && (e.metaKey || e.ctrlKey)) {
        e.preventDefault();
        open();
        return;
      }
      if (typing || e.metaKey || e.ctrlKey || e.altKey || document.querySelector("dialog[open]")) return;
      if (e.key === "/" || e.key === "c") {
        e.preventDefault();
        open();
      } else if (e.key === "g") {
        g = Date.now();
      } else if (g && Date.now() - g < 1200 && JUMPS[e.key]) {
        g = 0;
        const href = JUMPS[e.key];
        if (visibleHrefs([{ href }], hidden).length) router.push(href);
      } else g = 0;
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, router, hidden]);
}

export type CaptureCtx = { today: string; currency: string; habits: HabitRef[]; projects: { id: string; name: string }[]; hidden: string[] };

/**
 * Search everything and jump anywhere, like Notion's quick find: pages, quick
 * actions, and your notes, projects, tasks, goals and habits.
 */
export function CommandPalette({ variant, ctx }: { variant: "sidebar" | "icon"; ctx: CaptureCtx }) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDialogElement>(null);
  const show = useMemo(() => () => setOpen(true), []);
  useHotkey(variant === "sidebar" ? show : noop, ctx.hidden);

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);

  return (
    <>
      {variant === "sidebar" ? (
        <button type="button" onClick={show} className="flex w-full items-center gap-2 rounded-lg border border-border bg-surface/60 px-2.5 py-2 text-sm text-muted transition hover:bg-surface-2">
          <Search className="size-4" /> Capture or search
          <kbd className="ml-auto rounded border border-border px-1.5 text-[10px] font-medium">⌘K</kbd>
        </button>
      ) : (
        <button type="button" onClick={show} aria-label="Search" className="flex size-10 items-center justify-center rounded-full text-muted active:bg-surface-2">
          <Search className="size-5" />
        </button>
      )}
      <dialog
        ref={ref}
        aria-label="Capture or search"
        onClose={() => setOpen(false)}
        onClick={(e) => e.target === ref.current && setOpen(false)}
        className="mx-auto mt-[max(env(safe-area-inset-top),0.75rem)] w-[calc(100%-1.5rem)] max-w-lg animate-[toast-in_160ms_ease-out] overflow-hidden glass-strong rounded-2xl border p-0 text-text shadow-2xl sm:mt-[12vh]"
      >
        {open && <Palette onGo={() => setOpen(false)} ctx={ctx} />}
      </dialog>
    </>
  );
}

const noop = () => {};

function Palette({ onGo, ctx }: { onGo: () => void; ctx: CaptureCtx }) {
  const router = useRouter();
  const [q, setQ] = useState("");
  const [saving, setSaving] = useState(false);
  const [hits, setHits] = useState<SearchHit[]>([]);
  const [loading, setLoading] = useState(false);
  const [active, setActive] = useState(0);
  const listRef = useRef<HTMLUListElement>(null);

  useEffect(() => {
    const term = q.trim();
    if (term.length < 2) {
      setHits([]);
      return;
    }
    let stale = false;
    setLoading(true);
    const t = setTimeout(() => {
      searchEverything(term)
        .then((r) => !stale && setHits(r))
        .catch(() => !stale && setHits([]))
        .finally(() => !stale && setLoading(false));
    }, 200);
    return () => {
      stale = true;
      clearTimeout(t);
    };
  }, [q]);

  const capture = useMemo(() => parseCapture(q, { today: ctx.today, habits: ctx.habits, projects: ctx.projects }), [q, ctx]);

  const rows: Row[] = useMemo(() => {
    const term = q.trim().toLowerCase();
    const pages: Row[] = visibleHrefs(NAV, ctx.hidden).filter((n) => !term || n.label.toLowerCase().includes(term) || n.blurb.toLowerCase().includes(term)).map((n) => ({ key: n.href, title: n.label, sub: n.blurb, href: n.href, group: "Go to", Icon: n.icon }));
    const actions = visibleHrefs(ACTIONS, ctx.hidden).filter((a) => !term || a.title.toLowerCase().includes(term));
    const found: Row[] = hits.map((h, i) => ({ key: `h${i}`, title: h.title, sub: h.sub, href: h.href, group: h.kind }));
    if (!term) return [...actions, ...pages];
    const rest = [...found, ...actions, ...pages.slice(0, 6)];
    if (!capture) return rest;
    const row: Row = { key: "capture", title: describeCapture(capture, (n) => formatMoney(n, ctx.currency), ctx.today), href: "", group: "Capture", Icon: capture.kind === "task" && !capture.due_date ? Inbox : Zap, capture };
    // A plain line that also matches a page or something you have is probably a search.
    const plain = capture.kind === "task" && !capture.due_date && capture.priority === 2 && !capture.tags.length && !capture.project_id && !/^(?:todo|task|t)\s*:?\s/i.test(q.trim());
    return plain && rest.length ? [...rest, row] : [row, ...rest];
  }, [q, hits, capture, ctx]);

  useEffect(() => setActive(0), [rows.length, q]);
  useEffect(() => {
    listRef.current?.querySelector(`[data-i="${active}"]`)?.scrollIntoView({ block: "nearest" });
  }, [active]);

  const save = async (c: Capture) => {
    if (saving) return;
    setSaving(true);
    const since = Date.now();
    try {
      const r = await saveCapture(c);
      if (!r.ok) {
        toast(r.error, { tone: "error" });
        return;
      }
      toast(r.message ?? "Saved");
      onGo();
      void syncNow();
    } catch (e) {
      if (isNetworkError(e) && (await keepForLater(since))) {
        toast(OFFLINE_SAVED);
        onGo();
        return;
      }
      toast(navigator.onLine ? "Couldn't save. Please try again." : "You're offline. Nothing was saved.", { tone: "error" });
    } finally {
      setSaving(false);
    }
  };

  const go = (r: Row) => {
    if (r.capture) return void save(r.capture);
    onGo();
    router.push(r.href);
  };

  return (
    <div>
      <div className="flex items-center gap-2 border-b border-border px-4">
        <Search className="size-4 shrink-0 text-muted" />
        <input
          autoFocus
          value={q}
          onChange={(e) => setQ(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === "ArrowDown") {
              e.preventDefault();
              setActive((a) => Math.min(rows.length - 1, a + 1));
            } else if (e.key === "ArrowUp") {
              e.preventDefault();
              setActive((a) => Math.max(0, a - 1));
            } else if (e.key === "Enter" && (e.metaKey || e.ctrlKey || e.shiftKey) && capture) {
              // Ctrl/⌘+Enter always captures, whatever is highlighted.
              e.preventDefault();
              void save(capture);
            } else if (e.key === "Enter" && rows[active]) {
              e.preventDefault();
              go(rows[active]);
            }
          }}
          placeholder="Capture anything, or search"
          aria-label="Capture or search"
          role="combobox"
          aria-expanded
          aria-controls="palette-list"
          className="h-14 min-w-0 flex-1 bg-transparent text-base outline-none placeholder:text-muted/70"
        />
        <button type="button" onClick={onGo} aria-label="Close" className="-mr-2 rounded-full p-2 text-muted hover:bg-surface-2">
          <X className="size-4" />
        </button>
      </div>
      <ul ref={listRef} id="palette-list" role="listbox" className="max-h-[min(60dvh,26rem)] overflow-y-auto p-2">
        {rows.map((r, i) => (
          <li key={r.key} role="option" aria-selected={i === active} data-i={i}>
            {(i === 0 || rows[i - 1].group !== r.group) && <div className="px-2 pb-1 pt-2 text-[10px] font-semibold uppercase tracking-wider text-muted">{r.group}</div>}
            <button type="button" onClick={() => go(r)} onMouseMove={() => setActive(i)} className={cn("flex w-full items-center gap-3 rounded-lg px-2.5 py-2 text-left text-sm", i === active && "bg-accent-soft")}>
              {r.Icon && <r.Icon className={cn("size-4 shrink-0", i === active ? "text-accent" : "text-muted")} />}
              <span className="min-w-0 flex-1">
                <span className="block truncate">{r.title}</span>
                {r.sub && <span className="block truncate text-xs text-muted">{r.sub}</span>}
              </span>
              {i === active && <CornerDownLeft className="hidden size-3.5 text-muted sm:block" />}
            </button>
          </li>
        ))}
        {q.trim().length >= 2 && !loading && hits.length === 0 && !capture && <li className="px-3 py-2 text-xs text-muted">Nothing in your notes, projects or tasks matches “{q.trim()}”.</li>}
        {loading && <li className="px-3 py-2 text-xs text-muted">Searching…</li>}
      </ul>
      <div className="hidden flex-wrap gap-x-3 gap-y-1 border-t border-border px-4 py-2 text-[11px] text-muted sm:flex">
        <span>
          Try <b className="font-medium text-text">Spend 450 coffee #food</b> or <b className="font-medium text-text">Submit report tomorrow 5pm !high</b>
        </span>
        <span className="ml-auto">
          <kbd>Ctrl</kbd>+<kbd>Enter</kbd> capture · <kbd>g</kbd> <kbd>i</kbd> inbox
        </span>
      </div>
    </div>
  );
}
