import { requireUser } from "@/lib/supabase/server";
import { getProfile } from "@/lib/profile";
import { addDays, dateRange, localToday } from "@/lib/calc/dates";
import { daysToFinish, pagesByDay, practiceMinutes, readingStreak } from "@/lib/calc/learning";
import { getLearning } from "@/lib/learning-data";
import { Card, CardTitle, PageHeader, Stat } from "@/components/ui";
import { MiniBars } from "@/components/mini-bars";
import { AddSection } from "@/features/life/add-section";
import { BookForm, BookRow, CourseForm, CourseRow, SkillForm, SkillRow } from "@/features/learn/learn-client";

export const metadata = { title: "Learn · Personal OS" };

export default async function LearnPage() {
  const { supabase, user } = await requireUser();
  const profile = await getProfile(supabase, user.id);
  const today = localToday(profile.timezone);
  const yearStart = `${today.slice(0, 4)}-01-01`;
  const since = addDays(today, -60) < yearStart ? addDays(today, -60) : yearStart;
  const { books, logs, courses, skills, practice } = await getLearning(supabase, user.id, since);
  const week = dateRange(addDays(today, -6), today);
  const reading = books.filter((b) => b.status === "reading");
  const want = books.filter((b) => b.status === "want");
  const done = books.filter((b) => b.status === "finished" || b.status === "dropped");
  const finishedThisYear = books.filter((b) => b.status === "finished" && (b.finished_on ?? "") >= yearStart).length;
  const pagesThisYear = logs.filter((l) => l.log_date >= yearStart).reduce((s, l) => s + l.pages, 0);
  const streak = readingStreak(logs, today, addDays);
  const practised = practiceMinutes(practice, addDays(today, -29));

  return (
    <div className="space-y-5">
      <PageHeader title="Learn" sub="Books, courses and skills you're building" />

      <div className="grid grid-cols-3 gap-2">
        <Stat label={`Books in ${today.slice(0, 4)}`} value={finishedThisYear} />
        <Stat label="Pages this year" value={pagesThisYear.toLocaleString("en-IN")} />
        <Stat label="Reading streak" value={`${streak} ${streak === 1 ? "day" : "days"}`} />
      </div>

      <Card>
        <CardTitle>Reading</CardTitle>
        {reading.length ? (
          <ul className="divide-y divide-border">
            {reading.map((b) => (
              <BookRow key={b.id} book={b} eta={daysToFinish(b, logs, today, addDays)} />
            ))}
          </ul>
        ) : (
          <p className="text-sm text-muted">Add the book you&apos;re reading, then type the page you&apos;re on whenever you stop. Pages read are counted for you.</p>
        )}
        <AddSection label="Add a book" startOpen={books.length === 0}>
          <BookForm />
        </AddSection>
        {logs.length > 0 && (
          <div className="mt-4">
            <div className="mb-1 text-xs font-medium text-muted">Pages, last 7 days</div>
            <MiniBars days={pagesByDay(logs, week)} label="Pages read in the last 7 days" />
          </div>
        )}
      </Card>

      {want.length > 0 && (
        <Card>
          <CardTitle>Want to read</CardTitle>
          <ul className="divide-y divide-border">
            {want.map((b) => (
              <BookRow key={b.id} book={b} eta={null} />
            ))}
          </ul>
        </Card>
      )}

      <div className="grid gap-5 lg:grid-cols-2">
        <Card>
          <CardTitle>Courses</CardTitle>
          {courses.length ? (
            <ul className="divide-y divide-border">
              {courses.map((c) => (
                <CourseRow key={c.id} course={c} />
              ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">Online courses, classes, certifications. Tap + after each lesson.</p>
          )}
          <AddSection label="Add a course" startOpen={false}>
            <CourseForm />
          </AddSection>
        </Card>

        <Card>
          <CardTitle>Skills</CardTitle>
          {skills.length ? (
            <ul className="divide-y divide-border">
              {skills.map((s) => (
                <SkillRow key={s.id} skill={s} minutes={practised.get(s.id) ?? 0} />
              ))}
            </ul>
          ) : (
            <p className="text-sm text-muted">Rate yourself from 1 to 10, log practice, and level up as you improve.</p>
          )}
          <AddSection label="Add a skill" startOpen={false}>
            <SkillForm />
          </AddSection>
        </Card>
      </div>

      {done.length > 0 && (
        <Card>
          <CardTitle>Finished books</CardTitle>
          <ul className="divide-y divide-border">
            {done.map((b) => (
              <BookRow key={b.id} book={b} eta={null} />
            ))}
          </ul>
        </Card>
      )}
    </div>
  );
}
