export type Household = { id: string; name: string; invite_code: string };
export type Member = { user_id: string; display_name: string; role: "owner" | "member"; joined_at: string };
export type HouseItem = {
  id: string;
  kind: "grocery" | "todo";
  title: string;
  quantity: string | null;
  due_on: string | null;
  assigned_to: string | null;
  done_at: string | null;
  done_by: string | null;
  created_by: string | null;
  created_at: string;
};

/** Open to-dos first, overdue and soonest due at the top, undated after; done ones last, newest first. */
export function sortTodos(items: HouseItem[]): HouseItem[] {
  return [...items].sort((a, b) => {
    if (!!a.done_at !== !!b.done_at) return a.done_at ? 1 : -1;
    if (a.done_at && b.done_at) return b.done_at.localeCompare(a.done_at);
    if (a.due_on !== b.due_on) {
      if (!a.due_on) return 1;
      if (!b.due_on) return -1;
      return a.due_on.localeCompare(b.due_on);
    }
    return a.created_at.localeCompare(b.created_at);
  });
}

/** Open to-dos for me today: given to me (or to anyone) and due today or earlier. */
export function myDueTodos(items: HouseItem[], me: string, today: string): HouseItem[] {
  return sortTodos(
    items.filter((i) => i.kind === "todo" && !i.done_at && i.due_on != null && i.due_on <= today && (i.assigned_to === null || i.assigned_to === me)),
  );
}

export function memberName(members: Member[], id: string | null, me?: string): string | null {
  if (!id) return null;
  if (id === me) return "you";
  return members.find((m) => m.user_id === id)?.display_name ?? null;
}

/** Invite codes are 10 letters and digits; people may type them with spaces or dashes. */
export function cleanCode(s: string): string {
  return s.replace(/[^a-z0-9]/gi, "").toUpperCase();
}
