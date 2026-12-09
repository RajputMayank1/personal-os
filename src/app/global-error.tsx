"use client";

import { useEffect } from "react";
import { reportError } from "@/lib/monitoring/report";

/** Last resort, if even the outer frame of the app fails: plain HTML with a reload. */
export default function GlobalError({ error }: { error: Error & { digest?: string } }) {
  useEffect(() => {
    reportError(error);
  }, [error]);
  return (
    <html lang="en">
      <body style={{ margin: 0, fontFamily: "system-ui, sans-serif", minHeight: "100dvh", display: "flex", alignItems: "center", justifyContent: "center", textAlign: "center", padding: 24 }}>
        <div>
          <p style={{ fontWeight: 600 }}>SelfStacker couldn&apos;t open just now.</p>
          <p style={{ color: "#6b6b66", fontSize: 14 }}>Your data is safe. Check your connection and try again.</p>
          <button onClick={() => location.reload()} style={{ marginTop: 12, background: "#3b5bdb", color: "#fff", border: 0, borderRadius: 10, padding: "10px 18px", fontSize: 15, fontWeight: 600 }}>
            Try again
          </button>
        </div>
      </body>
    </html>
  );
}
