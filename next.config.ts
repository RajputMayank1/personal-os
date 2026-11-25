import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  experimental: {
    // Going back to a screen you opened in the last 30 seconds is instant (no
    // server trip). Any save clears this, so you never see out-of-date numbers.
    staleTimes: { dynamic: 30 },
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
