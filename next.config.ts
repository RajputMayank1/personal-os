import type { NextConfig } from "next";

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

export default nextConfig;
