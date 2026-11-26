import type { MetadataRoute } from "next";

// Bump when the icons change, so phones fetch the new ones instead of a cached copy.
const V = "?v=2";

export default function manifest(): MetadataRoute.Manifest {
  return {
    // Never change the id: it's how a phone knows an update is the same installed app.
    id: "/",
    name: "Personal OS",
    short_name: "Personal OS",
    description: "Track your days, money, mood and progress in a minute a day.",
    start_url: "/",
    scope: "/",
    display: "standalone",
    display_override: ["standalone"],
    orientation: "portrait",
    background_color: "#f7f7f5",
    theme_color: "#f7f7f5",
    prefer_related_applications: false,
    categories: ["productivity", "lifestyle", "finance"],
    icons: [
      { src: `/icons/icon-192.png${V}`, sizes: "192x192", type: "image/png", purpose: "any" },
      { src: `/icons/icon-512.png${V}`, sizes: "512x512", type: "image/png", purpose: "any" },
      { src: `/icons/maskable-192.png${V}`, sizes: "192x192", type: "image/png", purpose: "maskable" },
      { src: `/icons/maskable-512.png${V}`, sizes: "512x512", type: "image/png", purpose: "maskable" },
    ],
    // Long-press the app icon for these.
    shortcuts: [
      { name: "Quick log", short_name: "Log", url: "/?from=shortcut", icons: [{ src: `/icons/icon-192.png${V}`, sizes: "192x192" }] },
      { name: "Money", url: "/money", icons: [{ src: `/icons/icon-192.png${V}`, sizes: "192x192" }] },
      { name: "Habits", url: "/habits", icons: [{ src: `/icons/icon-192.png${V}`, sizes: "192x192" }] },
      { name: "Focus timer", short_name: "Focus", url: "/focus", icons: [{ src: `/icons/icon-192.png${V}`, sizes: "192x192" }] },
    ],
  };
}
