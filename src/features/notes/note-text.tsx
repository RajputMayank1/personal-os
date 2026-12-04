"use client";

import { Fragment } from "react";
import { cn } from "@/components/ui";
import { inlineMarkdown, markdownBlocks } from "@/lib/calc/notes";

/**
 * A note's text with light Markdown: headings, bullets, quotes, **bold**,
 * *italic*, `code`, links and [[note links]]. Tapping a [[link]] calls onLink
 * with the title it points at.
 */
export function NoteText({ text, onLink, exists, className }: { text: string; onLink?: (title: string) => void; exists?: (title: string) => boolean; className?: string }) {
  const inline = (line: string) =>
    inlineMarkdown(line).map((p, i) => {
      switch (p.t) {
        case "bold":
          return <strong key={i}>{p.v}</strong>;
        case "italic":
          return <em key={i}>{p.v}</em>;
        case "code":
          return (
            <code key={i} className="rounded bg-surface-2 px-1 text-[0.9em]">
              {p.v}
            </code>
          );
        case "link":
          return (
            <a key={i} href={p.href} target="_blank" rel="noopener noreferrer nofollow" className="relative z-10 text-accent underline underline-offset-2">
              {p.v}
            </a>
          );
        case "wiki": {
          const found = exists?.(p.target) ?? true;
          return onLink ? (
            <button
              key={i}
              type="button"
              onClick={(e) => {
                e.stopPropagation();
                onLink(p.target);
              }}
              title={found ? `Open “${p.target}”` : `Create “${p.target}”`}
              className={cn("relative z-10 rounded px-0.5 font-medium text-accent hover:bg-accent-soft", !found && "border-b border-dashed border-accent/60 opacity-80")}
            >
              {p.v}
            </button>
          ) : (
            <span key={i} className="font-medium text-accent">
              {p.v}
            </span>
          );
        }
        default:
          return <Fragment key={i}>{p.v}</Fragment>;
      }
    });
  return (
    <div className={cn("space-y-0.5 break-words", className)}>
      {markdownBlocks(text).map((b, i) => {
        switch (b.t) {
          case "h":
            return (
              <div key={i} className={cn("font-semibold", b.level === 1 ? "text-[1.1em]" : b.level === 2 ? "text-[1.05em]" : "")}>
                {inline(b.v)}
              </div>
            );
          case "li":
            return (
              <div key={i} className={cn("flex gap-1.5 pl-1", b.done && "text-muted line-through")}>
                <span aria-hidden>{b.done === undefined ? "•" : b.done ? "☑" : "☐"}</span>
                <span className="min-w-0">{inline(b.v)}</span>
              </div>
            );
          case "quote":
            return (
              <div key={i} className="border-l-2 border-border pl-2 text-muted">
                {inline(b.v)}
              </div>
            );
          case "gap":
            return <div key={i} className="h-2" />;
          default:
            return <div key={i}>{inline(b.v)}</div>;
        }
      })}
    </div>
  );
}
