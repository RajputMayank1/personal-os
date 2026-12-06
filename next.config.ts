import type { NextConfig } from "next";
import { withSentryConfig } from "@sentry/nextjs/config";

const nextConfig: NextConfig = {
  experimental: {
    // Going back to a screen you opened in the last 30 seconds is instant (no
    // server trip). Screens fetched ahead of time (every screen when the app
    // opens, see components/data-sync.tsx) are kept for 30 minutes. Any save
    // refreshes them in the background, so you never see out-of-date numbers.
    staleTimes: { dynamic: 30, static: 1800 },
  },
  async headers() {
    return [
      {
        source: "/sw.js",
        headers: [
          { key: "Cache-Control", value: "no-cache" },
          { key: "Service-Worker-Allowed", value: "/" },
        ],
      },
    ];
  },
};

// Crash reports (docs/MONITORING.md). Without SENTRY_AUTH_TOKEN the build skips
// uploading source maps, so reports show built code instead of the original.
export default withSentryConfig(nextConfig, {
  org: process.env.SENTRY_ORG,
  project: process.env.SENTRY_PROJECT,
  authToken: process.env.SENTRY_AUTH_TOKEN,
  silent: !process.env.CI,
  sourcemaps: { disable: !process.env.SENTRY_AUTH_TOKEN, deleteSourcemapsAfterUpload: true },
  telemetry: false,
  // Errors only: leave out the speed-tracing and screen-recording code, so the app stays light.
  bundleSizeOptimizations: { excludeDebugStatements: true, excludeTracing: true, excludeReplayIframe: true, excludeReplayShadowDom: true, excludeReplayWorker: true },
});
