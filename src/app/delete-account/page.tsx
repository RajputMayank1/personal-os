import Link from "next/link";
import { LegalPage, SupportContact } from "@/components/legal-page";

export const metadata = { title: "Delete your account · Personal OS" };

export default function DeleteAccountPage() {
  return (
    <LegalPage title="Delete your Personal OS account" updated="25 November 2026">
      <p>You can delete your account and all of its data yourself, at any time, from the app or from any web browser.</p>

      <h2>Steps</h2>
      <ol className="ml-5 list-decimal space-y-1">
        <li className="list-decimal">
          Sign in at <Link className="text-accent underline" href="/login">this site</Link> (or open the app).
        </li>
        <li className="list-decimal">Go to <b>Settings</b>.</li>
        <li className="list-decimal">Optionally, download a copy of your data under <b>Your data</b>.</li>
        <li className="list-decimal">Under <b>Delete account</b>, type DELETE and confirm.</li>
      </ol>

      <h2>What is deleted</h2>
      <p>
        Your sign-in, profile, settings, check-ins, tasks, accounts and transactions are deleted permanently and
        immediately. Nothing is kept afterwards, except routine encrypted backups held by our database provider, which
        expire on their normal schedule.
      </p>

      <h2>Can&apos;t sign in?</h2>
      <p>Email <SupportContact /> from the address you signed up with and we will delete the account for you.</p>
    </LegalPage>
  );
}
