"use client";

import { useEffect, useMemo, useOptimistic, useRef, useState, type KeyboardEvent, type ReactNode } from "react";
import { Archive, ArchiveRestore, CheckSquare, Palette, Pin, Plus, Search, Tag, Trash2, X } from "lucide-react";
import { useMutation } from "@/components/use-mutation";
import { toast } from "@/components/toast";
import { Button, EmptyState, cn, inputClass } from "@/components/ui";
import { NOTE_COLORS, allLabels, backlinks, filterNotes, findByTitle, itemsToText, noteColor, textToItems, wikiLinks, type Note, type NoteColor, type NoteItem } from "@/lib/calc/notes";
import { NoteText } from "./note-text";
import { deleteNote, saveNote, setNoteFlag, toggleNoteItem } from "./actions";

type ProjectRef = { id: string; name: string; emoji: string | null };

/** The notes screen: quick capture at the top, then pinned and other notes in a masonry grid. */
export function NotesBoard({ notes, projects, startNew, initialQuery = "" }: { notes: Note[]; projects: ProjectRef[]; startNew?: boolean; initialQuery?: string }) {
  const [query, setQuery] = useState(initialQuery);
  const [label, setLabel] = useState<string | null>(null);
  const [archive, setArchive] = useState(false);
  const labels = useMemo(() => allLabels(notes), [notes]);
  const shown = filterNotes(
    notes.filter((n) => n.archived === archive),
    query,
    label,
  );
  const pinned = shown.filter((n) => n.pinned);
  const others = shown.filter((n) => !n.pinned);
  const archivedCount = notes.filter((n) => n.archived).length;

  return (
    <div className="space-y-4">
      <div className="relative">
        <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted" />
        <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Search notes" aria-label="Search notes" className={cn(inputClass, "pl-9")} type="search" />
      </div>
      {(labels.length > 0 || archivedCount > 0) && (
        <div className="-mx-4 flex gap-1.5 overflow-x-auto px-4 pb-1 [scrollbar-width:none]">
          <Chip active={!label && !archive} onClick={() => (setLabel(null), setArchive(false))}>
            All
          </Chip>
          {labels.map((l) => (
            <Chip key={l} active={label === l} onClick={() => setLabel(label === l ? null : l)}>
              <Tag className="size-3" /> {l}
            </Chip>
          ))}
          {archivedCount > 0 && (
            <Chip active={archive} onClick={() => setArchive(!archive)}>
              <Archive className="size-3" /> Archive · {archivedCount}
            </Chip>
          )}
        </div>
      )}

      {!archive && <NoteComposer projects={projects} labels={labels} startOpen={startNew} />}

      {shown.length === 0 ? (
        <EmptyState title={query || label ? "No notes match" : archive ? "Nothing archived" : "Your ideas live here"} icon={<CheckSquare />}>
          {query || label ? "Try another word or label." : archive ? "" : "Jot down an idea, a list or a reminder. Pin what matters and colour-code the rest."}
        </EmptyState>
      ) : (
        <>
          {pinned.length > 0 && <NoteGrid title="Pinned" notes={pinned} projects={projects} labels={labels} allNotes={notes} />}
          <NoteGrid title={pinned.length ? "Others" : undefined} notes={others} projects={projects} labels={labels} allNotes={notes} />
        </>
      )}
    </div>
  );
}

function Chip({ active, onClick, children }: { active: boolean; onClick: () => void; children: ReactNode }) {
  return (
    <button type="button" onClick={onClick} aria-pressed={active} className={cn("flex shrink-0 items-center gap-1 rounded-full border px-3 py-1.5 text-xs font-medium transition", active ? "border-accent bg-accent-soft text-accent" : "glass text-muted hover:text-text")}>
      {children}
    </button>
  );
}

/** Two columns on phones, three or four on wider screens, each note as tall as it needs. */
export function NoteGrid({ title, notes, projects, labels, allNotes }: { title?: string; notes: Note[]; projects: ProjectRef[]; labels: string[]; /** Every note, so [[links]] can reach notes outside this grid. */ allNotes?: Note[] }) {
  const [open, setOpen] = useState<Note | null>(null);
  const everyNote = allNotes ?? notes;
  const { run } = useMutation();
  // A [[link]] opens its note, or makes one with that title.
  const openLink = (target: string) => {
    const found = findByTitle(everyNote, target);
    if (found) return setOpen(found);
    run(async () => {
      const r = await saveNote({ id: null, title: target.slice(0, 120), body: "", items: null, color: "default", pinned: false, labels: [], project_id: null });
      if (r.ok) toast(`Made a note called “${target}”`);
      return r.ok ? { ok: true } : r;
    });
  };
  const exists = (t: string) => !!findByTitle(everyNote, t);
  if (!notes.length) return null;
  return (
    <section>
      {title && <h2 className="mb-2 px-1 text-xs font-semibold uppercase tracking-wider text-muted">{title}</h2>}
      <div className="columns-2 gap-3 sm:columns-3 lg:columns-4">
        {notes.map((n) => (
          <NoteCard key={n.id} note={n} onOpen={() => setOpen(n)} projects={projects} onLink={openLink} exists={exists} />
        ))}
      </div>
      {open && (
        <Sheet onClose={() => setOpen(null)} label="Edit note">
          <NoteEditor key={open.id} note={open} projects={projects} labels={labels} onDone={() => setOpen(null)} allNotes={everyNote} onOpenNote={setOpen} />
        </Sheet>
      )}
    </section>
  );
}

function NoteCard({ note, onOpen, projects, onLink, exists }: { note: Note; onOpen: () => void; projects: ProjectRef[]; onLink?: (title: string) => void; exists?: (title: string) => boolean }) {
  const { run } = useMutation();
  const [items, tickItem] = useOptimistic(note.items, (list, [index, done]: [number, boolean]) => list?.map((x, j) => (j === index ? { ...x, done } : x)) ?? null);
  const [pinned, setPinned] = useOptimistic(note.pinned);
  const project = projects.find((p) => p.id === note.project_id);
  const indexed = (items ?? []).map((item, index) => ({ ...item, index }));
  const open = indexed.filter((i) => !i.done);
  const ticked = indexed.filter((i) => i.done);

  const tick = (index: number, done: boolean) => run(() => toggleNoteItem(note.id, index, done), () => tickItem([index, done]));

  return (
    <article className={cn("glass group relative mb-3 break-inside-avoid rounded-2xl border p-3.5 text-sm transition hover:shadow-md", noteColor(note.color).card)}>
      <button type="button" onClick={onOpen} className="absolute inset-0 rounded-2xl" aria-label={`Open note ${note.title ?? (note.body ?? "").slice(0, 30)}`} />
      <button
        type="button"
        aria-label={pinned ? "Unpin" : "Pin"}
        onClick={() => run(() => setNoteFlag(note.id, "pinned", !pinned), () => setPinned(!pinned))}
        className={cn("relative float-right -mr-1.5 -mt-1.5 rounded-full p-1.5 text-muted transition hover:bg-surface-2", !pinned && "opacity-60 sm:opacity-0 sm:group-hover:opacity-100")}
      >
        {pinned ? <Pin className="size-4 fill-current text-accent" /> : <Pin className="size-4" />}
      </button>
      {note.title && <h3 className="mb-1 break-words pr-5 font-semibold leading-snug">{note.title}</h3>}
      {note.body && <NoteText text={note.body} onLink={onLink} exists={exists} className="line-clamp-[12] text-[13px] leading-relaxed" />}
      {items && (
        <ul className="mt-1 space-y-1">
          {open.slice(0, 8).map((i) => (
            <li key={i.index} className="relative flex items-start gap-2">
              <input type="checkbox" checked={false} onChange={() => tick(i.index, true)} aria-label={`Tick ${i.text}`} className="mt-0.5 size-4 shrink-0 accent-[var(--color-accent)]" />
              <span className="break-words text-[13px]">{i.text}</span>
            </li>
          ))}
          {open.length > 8 && <li className="text-xs text-muted">+{open.length - 8} more</li>}
          {ticked.length > 0 && <li className="pt-0.5 text-xs text-muted">{ticked.length} ticked</li>}
        </ul>
      )}
      {(note.labels.length > 0 || project) && (
        <div className="mt-2 flex flex-wrap gap-1">
          {project && (
            <span className="rounded-full bg-accent-soft px-2 py-0.5 text-[10px] font-medium text-accent">
              {project.emoji ?? "📁"} {project.name}
            </span>
          )}
          {note.labels.map((l) => (
            <span key={l} className="rounded-full bg-surface-2/80 px-2 py-0.5 text-[10px] font-medium text-muted">
              {l}
            </span>
          ))}
        </div>
      )}
    </article>
  );
}

/** "Take a note…" bar that opens into the full editor, like Keep. */
export function NoteComposer({ projects, labels, startOpen, projectId }: { projects: ProjectRef[]; labels: string[]; startOpen?: boolean; projectId?: string }) {
  const [open, setOpen] = useState<null | "text" | "list">(startOpen ? "text" : null);
  if (open)
    return (
      <div className="glass rounded-2xl border p-3.5">
        <NoteEditor projects={projects} labels={labels} checklist={open === "list"} projectId={projectId} onDone={() => setOpen(null)} autoFocus />
      </div>
    );
  return (
    <div className="glass flex items-center rounded-2xl border pr-1.5 shadow-sm">
      <button type="button" onClick={() => setOpen("text")} className="flex-1 px-4 py-3.5 text-left text-sm text-muted">
        Take a note…
      </button>
      <button type="button" onClick={() => setOpen("list")} aria-label="New checklist" className="rounded-full p-2.5 text-muted hover:bg-surface-2">
        <CheckSquare className="size-5" />
      </button>
    </div>
  );
}

/** Editing a note. Closing saves, so nothing you typed is lost. */
export function NoteEditor({
  note,
  projects,
  labels,
  checklist,
  projectId,
  onDone,
  autoFocus,
  allNotes,
  onOpenNote,
}: {
  note?: Note;
  projects: ProjectRef[];
  labels: string[];
  checklist?: boolean;
  projectId?: string;
  onDone: () => void;
  autoFocus?: boolean;
  allNotes?: Note[];
  onOpenNote?: (n: Note) => void;
}) {
  const { run, pending } = useMutation();
  const [title, setTitle] = useState(note?.title ?? "");
  const [body, setBody] = useState(note?.body ?? "");
  const [items, setItems] = useState<NoteItem[] | null>(note?.items ?? (checklist ? [{ text: "", done: false }] : null));
  const [color, setColor] = useState<NoteColor>(note?.color ?? "default");
  const [pinned, setPinned] = useState(note?.pinned ?? false);
  const [tags, setTags] = useState<string[]>(note?.labels ?? []);
  const [project, setProject] = useState(note?.project_id ?? projectId ?? "");
  const [panel, setPanel] = useState<null | "color" | "labels">(null);
  const [newTag, setNewTag] = useState("");
  const listRef = useRef<HTMLUListElement>(null);
  const focusItem = useRef<number | null>(null);

  useEffect(() => {
    if (focusItem.current == null) return;
    const inputs = listRef.current?.querySelectorAll<HTMLInputElement>("input[type=text]");
    inputs?.[focusItem.current]?.focus();
    focusItem.current = null;
  });

  const save = () => {
    run(
      async () => {
        const r = await saveNote({ id: note?.id ?? null, title, body: items ? "" : body, items, color, pinned, labels: tags, project_id: project || null });
        if (r.ok && r.message && !["Saved", "Empty note discarded"].includes(r.message)) toast(r.message);
        return r;
      },
      onDone,
    );
  };

  const toggleList = () => {
    if (items) {
      setBody(itemsToText(items));
      setItems(null);
    } else {
      const list = textToItems(body);
      setItems(list.length ? list : [{ text: "", done: false }]);
      setBody("");
    }
  };

  const setItem = (k: number, patch: Partial<NoteItem>) => setItems((list) => list!.map((x, j) => (j === k ? { ...x, ...patch } : x)));
  const onItemKey = (k: number) => (e: KeyboardEvent<HTMLInputElement>) => {
    if (e.key === "Enter") {
      e.preventDefault();
      focusItem.current = k + 1;
      setItems((list) => [...list!.slice(0, k + 1), { text: "", done: false }, ...list!.slice(k + 1)].slice(0, 200));
    } else if (e.key === "Backspace" && !items![k].text && items!.length > 1) {
      e.preventDefault();
      focusItem.current = Math.max(0, k - 1);
      setItems((list) => list!.filter((_, j) => j !== k));
    }
  };

  const addTag = () => {
    const t = newTag.trim().replace(/^#/, "").slice(0, 30);
    if (t && !tags.some((x) => x.toLowerCase() === t.toLowerCase()) && tags.length < 10) setTags([...tags, t]);
    setNewTag("");
  };

  return (
    <div className={cn("-m-3.5 rounded-2xl p-3.5", noteColor(color).card)}>
      <div className="flex items-start gap-2">
        <input value={title} onChange={(e) => setTitle(e.target.value)} maxLength={120} placeholder="Title" aria-label="Title" className="min-w-0 flex-1 bg-transparent py-1 text-base font-semibold outline-none placeholder:text-muted/70" />
        <button type="button" aria-label={pinned ? "Unpin" : "Pin"} aria-pressed={pinned} onClick={() => setPinned(!pinned)} className="rounded-full p-1.5 text-muted hover:bg-surface-2">
          {pinned ? <Pin className="size-4 fill-current text-accent" /> : <Pin className="size-4" />}
        </button>
      </div>

      {items ? (
        <ul ref={listRef} className="mt-1 space-y-1">
          {items.map((i, k) => (
            <li key={k} className="flex items-center gap-2">
              <input type="checkbox" checked={i.done} onChange={(e) => setItem(k, { done: e.target.checked })} aria-label={`Done: ${i.text || "item"}`} className="size-4 shrink-0 accent-[var(--color-accent)]" />
              <input
                type="text"
                value={i.text}
                autoFocus={autoFocus && k === 0}
                onChange={(e) => setItem(k, { text: e.target.value })}
                onKeyDown={onItemKey(k)}
                maxLength={200}
                placeholder="List item"
                aria-label={`Item ${k + 1}`}
                className={cn("min-w-0 flex-1 bg-transparent py-1 text-sm outline-none placeholder:text-muted/70", i.done && "text-muted line-through")}
              />
              <button type="button" aria-label="Remove item" onClick={() => setItems((list) => (list!.length > 1 ? list!.filter((_, j) => j !== k) : [{ text: "", done: false }]))} className="rounded p-1 text-muted hover:bg-surface-2">
                <X className="size-3.5" />
              </button>
            </li>
          ))}
          <li>
            <button
              type="button"
              onClick={() => {
                focusItem.current = items.length;
                setItems([...items, { text: "", done: false }]);
              }}
              className="flex items-center gap-2 py-1 text-sm text-muted"
            >
              <Plus className="size-4" /> List item
            </button>
          </li>
        </ul>
      ) : (
        <AutoGrow value={body} onChange={setBody} autoFocus={autoFocus} />
      )}

      {allNotes && note && (() => {
        const linksTo = wikiLinks(items ? items.map((i) => i.text).join("\n") : body);
        const from = backlinks({ id: note.id, title }, allNotes);
        if (!linksTo.length && !from.length) return null;
        const go = (n: Note | undefined) => n && onOpenNote?.(n);
        return (
          <div className="mt-3 space-y-1.5 border-t border-border/60 pt-2 text-xs">
            {linksTo.length > 0 && (
              <div className="flex flex-wrap items-center gap-1">
                <span className="text-muted">Links to</span>
                {linksTo.map((t) => {
                  const target = findByTitle(allNotes, t);
                  return (
                    <button key={t} type="button" disabled={!target} onClick={() => go(target)} className={cn("rounded-full px-2 py-0.5", target ? "bg-accent-soft text-accent" : "bg-surface-2 text-muted")} title={target ? `Open ${t}` : "No note with this title yet"}>
                      {t}
                    </button>
                  );
                })}
              </div>
            )}
            {from.length > 0 && (
              <div className="flex flex-wrap items-center gap-1">
                <span className="text-muted">Linked from</span>
                {from.map((n) => (
                  <button key={n.id} type="button" onClick={() => go(n)} className="rounded-full bg-accent-soft px-2 py-0.5 text-accent">
                    {n.title || (n.body ?? "").slice(0, 30) || "Untitled"}
                  </button>
                ))}
              </div>
            )}
          </div>
        );
      })()}

      {tags.length > 0 && (
        <div className="mt-2 flex flex-wrap gap-1">
          {tags.map((t) => (
            <button key={t} type="button" onClick={() => setTags(tags.filter((x) => x !== t))} className="flex items-center gap-1 rounded-full bg-surface-2/80 px-2 py-0.5 text-[11px] text-muted" aria-label={`Remove label ${t}`}>
              {t} <X className="size-3" />
            </button>
          ))}
        </div>
      )}

      {panel === "color" && (
        <div className="mt-3 flex flex-wrap gap-2" role="radiogroup" aria-label="Colour">
          {NOTE_COLORS.map((c) => (
            <button key={c.id} type="button" role="radio" aria-checked={color === c.id} aria-label={c.label} onClick={() => setColor(c.id)} className={cn("size-8 rounded-full border-2 transition", c.swatch, color === c.id ? "border-accent scale-110" : "border-border")} />
          ))}
        </div>
      )}
      {panel === "labels" && (
        <div className="mt-3 space-y-2">
          <div className="flex flex-wrap gap-1.5">
            {labels
              .filter((l) => !tags.includes(l))
              .map((l) => (
                <button key={l} type="button" onClick={() => tags.length < 10 && setTags([...tags, l])} className="rounded-full border border-border px-2.5 py-1 text-xs text-muted hover:text-text">
                  + {l}
                </button>
              ))}
          </div>
          <div className="flex gap-2">
            <input value={newTag} onChange={(e) => setNewTag(e.target.value)} onKeyDown={(e) => e.key === "Enter" && (e.preventDefault(), addTag())} maxLength={30} placeholder="New label" aria-label="New label" className={inputClass} />
            <Button type="button" variant="secondary" onClick={addTag}>
              Add
            </Button>
          </div>
          {projects.length > 0 && (
            <select value={project} onChange={(e) => setProject(e.target.value)} aria-label="Project" className={inputClass}>
              <option value="">Not linked to a project</option>
              {projects.map((p) => (
                <option key={p.id} value={p.id}>
                  {p.emoji ?? "📁"} {p.name}
                </option>
              ))}
            </select>
          )}
        </div>
      )}

      <div className="mt-3 flex items-center gap-0.5">
        <IconBtn label={items ? "Plain text" : "Checklist"} onClick={toggleList} active={!!items}>
          <CheckSquare className="size-4" />
        </IconBtn>
        <IconBtn label="Colour" onClick={() => setPanel(panel === "color" ? null : "color")} active={panel === "color"}>
          <Palette className="size-4" />
        </IconBtn>
        <IconBtn label="Labels and project" onClick={() => setPanel(panel === "labels" ? null : "labels")} active={panel === "labels"}>
          <Tag className="size-4" />
        </IconBtn>
        {note && <NoteMenu note={note} onDone={onDone} />}
        <Button type="button" variant="ghost" className="ml-auto" disabled={pending} onClick={save}>
          {pending ? "Saving…" : "Close"}
        </Button>
      </div>
    </div>
  );
}

function NoteMenu({ note, onDone }: { note: Note; onDone: () => void }) {
  const { run, pending } = useMutation();
  const [armed, setArmed] = useState(false);
  return (
    <>
      <IconBtn label={note.archived ? "Unarchive" : "Archive"} disabled={pending} onClick={() => run(async () => { const r = await setNoteFlag(note.id, "archived", !note.archived); if (r.ok && r.message) toast(r.message); return r; }, onDone)}>
        {note.archived ? <ArchiveRestore className="size-4" /> : <Archive className="size-4" />}
      </IconBtn>
      {armed ? (
        <button type="button" onClick={() => run(async () => { const r = await deleteNote(note.id); if (r.ok) toast("Note deleted"); return r; }, onDone)} className="rounded-md bg-bad px-2 py-1 text-xs font-medium text-white">
          Delete?
        </button>
      ) : (
        <IconBtn label="Delete note" onClick={() => setArmed(true)}>
          <Trash2 className="size-4" />
        </IconBtn>
      )}
    </>
  );
}

function IconBtn({ label, onClick, active, disabled, children }: { label: string; onClick: () => void; active?: boolean; disabled?: boolean; children: ReactNode }) {
  return (
    <button type="button" aria-label={label} title={label} onClick={onClick} disabled={disabled} className={cn("rounded-full p-2 transition hover:bg-surface-2", active ? "text-accent" : "text-muted")}>
      {children}
    </button>
  );
}

function AutoGrow({ value, onChange, autoFocus }: { value: string; onChange: (v: string) => void; autoFocus?: boolean }) {
  const ref = useRef<HTMLTextAreaElement>(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    el.style.height = "auto";
    el.style.height = `${Math.min(el.scrollHeight, 480)}px`;
  }, [value]);
  return <textarea ref={ref} value={value} onChange={(e) => onChange(e.target.value)} autoFocus={autoFocus} maxLength={20000} rows={3} placeholder="Take a note… Markdown works, and [[Note name]] links to another note" aria-label="Note" className="mt-1 w-full resize-none bg-transparent text-sm leading-relaxed outline-none placeholder:text-muted/70" />;
}

/** A bottom sheet on phones, a centred box on wider screens (same look as Quick add). */
export function Sheet({ onClose, label, children }: { onClose: () => void; label: string; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (d && !d.open) d.showModal();
  }, []);
  return (
    <dialog
      ref={ref}
      aria-label={label}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && onClose()}
      className="mx-auto mb-0 mt-auto max-h-[92dvh] w-full max-w-none animate-[sheet-up_260ms_cubic-bezier(0.2,0.8,0.2,1)] overflow-y-auto glass-strong rounded-t-3xl border-t p-0 pb-[env(safe-area-inset-bottom)] text-text shadow-2xl sm:m-auto sm:w-[calc(100%-2rem)] sm:max-w-lg sm:animate-[toast-in_160ms_ease-out] sm:rounded-2xl sm:border sm:pb-0"
    >
      <div aria-hidden className="mx-auto mt-2.5 h-1 w-10 rounded-full bg-border sm:hidden" />
      <div className="p-5 pt-3 sm:pt-5">{children}</div>
    </dialog>
  );
}

