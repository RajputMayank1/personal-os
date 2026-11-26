import { cn } from "./ui";

/** The app mark: a ring with a dot, on an accent tile. */
export function Logo({ className, spin = false }: { className?: string; spin?: boolean }) {
  return (
    <svg viewBox="0 0 64 64" aria-hidden className={cn("shrink-0", className)}>
      <rect width="64" height="64" rx="16" className="fill-accent" />
      <circle cx="32" cy="32" r="14" fill="none" stroke="white" strokeOpacity={spin ? 0.3 : 1} strokeWidth="5" />
      {spin && (
        <circle
          cx="32"
          cy="32"
          r="14"
          fill="none"
          stroke="white"
          strokeWidth="5"
          strokeLinecap="round"
          strokeDasharray="30 58"
          className="origin-center animate-[spin_1.1s_linear_infinite]"
        />
      )}
      <circle cx="32" cy="32" r="4" fill="white" />
    </svg>
  );
}
