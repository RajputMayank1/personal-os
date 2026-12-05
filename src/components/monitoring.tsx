"use client";

import { useEffect } from "react";
import { startMonitoring } from "@/lib/monitoring/report";

/** Crash reports (off unless set up). Mounted once in the root layout. */
export function Monitoring() {
  useEffect(() => startMonitoring(), []);
  return null;
}
