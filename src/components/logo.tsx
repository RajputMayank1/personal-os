import { cn } from "./ui";

/** The app mark: a ring that's mostly filled, on the same gradient tile as the app icon. */
export function Logo({ className, spin = false }: { className?: string; spin?: boolean }) {
  return (
    <span
      aria-hidden
      className={cn(
        "inline-flex shrink-0 items-center justify-center rounded-[23%] bg-[radial-gradient(circle_at_30%_20%,rgb(255_255_255/0.22),transparent_60%),linear-gradient(135deg,#4c6ef5,#7048e8)]",
        className,
      )}
    >
      <svg viewBox="0 0 64 64" className="size-full">
        <circle cx="32" cy="32" r="15" fill="none" stroke="white" strokeOpacity={0.28} strokeWidth="5.5" />
        <circle
          cx="32"
          cy="32"
          r="15"
          fill="none"
          stroke="white"
          strokeWidth="5.5"
          strokeLinecap="round"
          strokeDasharray={spin ? "30 65" : "66 95"}
          transform="rotate(-90 32 32)"
          className={spin ? "origin-center animate-[spin_1.1s_linear_infinite]" : undefined}
        />
        <circle cx="32" cy="32" r="4.5" fill="white" />
      </svg>
    </span>
  );
}
