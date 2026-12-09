import { requireUser } from "@/lib/supabase/server";
import { getNotes } from "@/lib/notes-data";
import { PageHeader } from "@/components/ui";
import { NotesBoard } from "@/features/notes/notes-client";

export const metadata = { title: "Notes · SelfStacker" };

export default async function NotesPage({ searchParams }: { searchParams: Promise<{ new?: string; q?: string }> }) {
  const { supabase, user } = await requireUser();
  const [notes, { data: projects }, sp] = await Promise.all([
    getNotes(supabase, user.id),
    supabase.from("projects").select("id,name,emoji").eq("user_id", user.id).neq("status", "archived").order("name"),
    searchParams,
  ]);
  return (
    <div>
      <PageHeader title="Notes" sub="Ideas, lists and reminders, the moment you think of them" />
      <NotesBoard notes={notes} projects={projects ?? []} startNew={sp.new === "1"} initialQuery={sp.q?.slice(0, 60) ?? ""} />
    </div>
  );
}
