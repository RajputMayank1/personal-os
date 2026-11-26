export function SupportNote() {
  return (
    <div role="note" className="rounded-2xl border border-warn/40 bg-warn/10 p-4 text-sm">
      <p className="font-medium">Your mood has been low for most of the past week.</p>
      <p className="mt-1 text-muted">
        That&apos;s worth paying attention to. Talking to someone you trust can help, and free, confidential support is
        available any time from Tele-MANAS on <a className="font-medium text-text underline" href="tel:14416">14416</a>{" "}
        or <a className="font-medium text-text underline" href="tel:18008914416">1-800-891-4416</a>. If you are in danger,
        call <a className="font-medium text-text underline" href="tel:112">112</a>.
      </p>
      <p className="mt-2 text-xs text-muted">This tracker is not a medical tool; this note is based only on the moods you logged.</p>
    </div>
  );
}
