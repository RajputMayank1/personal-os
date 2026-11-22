import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Personal OS",
    short_name: "Personal OS",
    description: "Track your days, money, mood and progress in a minute a day.",
    start_url: "/",
    display: "standalone",
    background_color: "#f7f7f5",
    theme_color: "#3b5bdb",
    icons: [{ src: "/icon.svg", sizes: "any", type: "image/svg+xml" }],
  };
}
