/** Each screen fades in gently when you switch tabs, like a native app. */
export default function Template({ children }: { children: React.ReactNode }) {
  return <div className="animate-[page-in_180ms_ease-out]">{children}</div>;
}
