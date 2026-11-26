"use client";

import { useState, type ReactNode } from "react";

/** A collapsible "Add …" section that stays open while you add several in a row. */
export function AddSection({
  label,
  startOpen,
  children,
}: {
  label: string;
  startOpen: boolean;
  children: ReactNode;
}) {
  const [open, setOpen] = useState(startOpen);
  return (
    <details
      className="mt-3 rounded-lg border border-border p-3"
      open={open}
      onToggle={(e) => setOpen(e.currentTarget.open)}
    >
      <summary className="cursor-pointer text-sm font-medium">{label}</summary>
      <div className="mt-3">{children}</div>
    </details>
  );
}
