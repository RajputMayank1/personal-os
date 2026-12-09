import type { Metadata, Viewport } from "next";
import { Inter } from "next/font/google";
import "./globals.css";
import { Monitoring } from "@/components/monitoring";

const inter = Inter({ variable: "--font-inter", subsets: ["latin"] });

export const metadata: Metadata = {
  title: "SelfStacker",
  description: "Track your days, money, mood and progress in a minute a day.",
  applicationName: "SelfStacker",
  appleWebApp: { capable: true, title: "SelfStacker", statusBarStyle: "default" },
  icons: { icon: "/icon.svg?v=2", apple: "/apple-touch-icon.png?v=2" },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#f7f7f5" },
    { media: "(prefers-color-scheme: dark)", color: "#111113" },
  ],
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en">
      <body className={`${inter.variable} font-sans antialiased`}>
        <Monitoring />
        {children}
      </body>
    </html>
  );
}
