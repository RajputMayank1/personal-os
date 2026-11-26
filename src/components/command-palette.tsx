"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { CornerDownLeft, FolderPlus, Search, StickyNote, Timer, X } from "lucide-react";
import { NAV } from "./nav-items";
import { cn } from "./ui";
import { searchEverything, type SearchHit } from "@/features/search/actions";

type Row = { key: string; title: string; sub?: string; href: string; group: string; Icon?: typeof Search };

const ACTIONS: Row[] = [
  { key: "a-note", title: "New note", href: "/notes?new=1", group: "Actions", Icon: StickyNote },
  { key: "a-project", title: "New project", href: "/projects?new=1", group: "Actions", Icon: FolderPlus },
  { key: "a-meditate", title: "Start meditating", href: "/timelog?start=Meditation", group: "Actions", Icon: Timer },
];

/** Opens the palette from anywhere: ⌘K / Ctrl+K, or "/" when not typing. */
function useHotkey(open: () => void) {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const typing = e.target instanceof HTMLElement && (e.target.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(e.target.tagName));
      if ((e.key === "k" && (e.metaKey || e.ctrlKey)) || (e.key === "/" && !typing)) {
        e.preventDefault();
        open();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open]);
}

/**
 * Search everything and jump anywhere, like Notion's quick find: pages, quick
 * actions, and your notes, projects, tasks, goals and habits.
 */
export function CommandPalette({ variant }: { variant: "sidebar" | "icon" }) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDialogElement>(null);
  const show = useMemo(() => () => setOpen(true), []);
  useHotkey(variant === "sidebar" ? show : noop);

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
          <Search className="size-4" /> Search
          <kbd className="ml-auto rounded border border-border px-1.5 text-[10px] font-medium">⌘K</kbd>
        </button>
      ) : (
        <button type="button" onClick={show} aria-label="Search" className="flex size-10 items-center justify-center rounded-full text-muted active:bg-surface-2">
          <Search className="size-5" />
        </button>
      )}
      <dialog
        ref={ref}
        aria-label="Search"
        onClose={() => setOpen(false)}
        onClick={(e) => e.target === ref.current && setOpen(false)}
        className="mx-auto mt-[max(env(safe-area-inset-top),0.75rem)] w-[calc(100%-1.5rem)] max-w-lg animate-[toast-in_160ms_ease-out] overflow-hidden glass-strong rounded-2xl border p-0 text-text shadow-2xl sm:mt-[12vh]"
      >
        {open && <Palette onGo={() => setOpen(false)} />}
      </dialog>
    </>
  );
}

const noop = () => {};

function Palette({ onGo }: { onGo: () => void }) {
  const router = useRouter();
  const [q, setQ] = useState("");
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

  const rows: Row[] = useMemo(() => {
    const term = q.trim().toLowerCase();
    const pages: Row[] = NAV.filter((n) => !term || n.label.toLowerCase().includes(term) || n.blurb.toLowerCase().includes(term)).map((n) => ({ key: n.href, title: n.label, sub: n.blurb, href: n.href, group: "Go to", Icon: n.icon }));
    const actions = ACTIONS.filter((a) => !term || a.title.toLowerCase().includes(term));
    const found: Row[] = hits.map((h, i) => ({ key: `h${i}`, title: h.title, sub: h.sub, href: h.href, group: h.kind }));
    return term ? [...found, ...actions, ...pages.slice(0, 6)] : [...actions, ...pages];
  }, [q, hits]);

  useEffect(() => setActive(0), [rows.length, q]);
  useEffect(() => {
    listRef.current?.querySelector(`[data-i="${active}"]`)?.scrollIntoView({ block: "nearest" });
  }, [active]);

  const go = (r: Row) => {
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
            } else if (e.key === "Enter" && rows[active]) {
              e.preventDefault();
              go(rows[active]);
            }
          }}
          placeholder="Search notes, projects, tasks or pages"
          aria-label="Search"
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
        {q.trim().length >= 2 && !loading && hits.length === 0 && <li className="px-3 py-2 text-xs text-muted">Nothing in your notes, projects or tasks matches “{q.trim()}”.</li>}
        {loading && <li className="px-3 py-2 text-xs text-muted">Searching…</li>}
      </ul>
    </div>
  );
}
