"use client";

import { useEffect, useState, useTransition } from "react";
import { Bell, BellOff } from "lucide-react";
import { useFormAction } from "@/components/use-form-action";
import { FormMessage, SubmitButton } from "@/components/form-bits";
import { Button, Field, inputClass } from "@/components/ui";
import type { ActionResult } from "@/lib/types";
import { removePushSubscription, savePushSubscription, saveReminderTimes, sendTestPush } from "./push-actions";

type Status = "loading" | "unsupported" | "ios-install" | "blocked" | "off" | "on";

function urlBase64ToUint8Array(base64: string) {
  const padded = (base64 + "=".repeat((4 - (base64.length % 4)) % 4)).replace(/-/g, "+").replace(/_/g, "/");
  const raw = atob(padded);
  return Uint8Array.from(raw, (c) => c.charCodeAt(0));
}

function deviceName() {
  const ua = navigator.userAgent;
  const os = /Android/.test(ua) ? "Android" : /iPhone|iPad/.test(ua) ? "iPhone" : /Mac/.test(ua) ? "Mac" : /Windows/.test(ua) ? "Windows" : "Linux";
  const browser = /Edg\//.test(ua) ? "Edge" : /Firefox\//.test(ua) ? "Firefox" : /Chrome\//.test(ua) ? "Chrome" : /Safari\//.test(ua) ? "Safari" : "Browser";
  return `${browser} on ${os}`;
}

async function registration() {
  return (await navigator.serviceWorker.getRegistration()) ?? navigator.serviceWorker.register("/sw.js");
}

/** Turn reminders on or off for this device, test them, and pick the times. */
export function NotificationsCard({
  vapidKey,
  checkin,
  habits,
  life,
  motivation,
  motivation2,
  smart,
  briefing = false,
  devices,
}: {
  vapidKey: string | null;
  checkin: string | null;
  habits: string | null;
  life: string | null;
  motivation: string | null;
  motivation2: string | null;
  smart: boolean;
  briefing?: boolean;
  devices: number;
}) {
  const [status, setStatus] = useState<Status>("loading");
  const [msg, setMsg] = useState<ActionResult | null>(null);
  const [pending, start] = useTransition();
  const times = useFormAction(saveReminderTimes);

  useEffect(() => {
    (async () => {
      const ios = /iPhone|iPad/.test(navigator.userAgent);
      const standalone = window.matchMedia("(display-mode: standalone)").matches;
      if (!("serviceWorker" in navigator) || !("PushManager" in window) || !("Notification" in window)) {
        setStatus(ios && !standalone ? "ios-install" : "unsupported");
        return;
      }
      if (Notification.permission === "denied") return setStatus("blocked");
      const sub = await (await registration()).pushManager.getSubscription().catch(() => null);
      setStatus(sub && Notification.permission === "granted" ? "on" : "off");
    })();
  }, []);

  const turnOn = () =>
    start(async () => {
      setMsg(null);
      try {
        if ((await Notification.requestPermission()) !== "granted") {
          setStatus(Notification.permission === "denied" ? "blocked" : "off");
          return;
        }
        const reg = await registration();
        await navigator.serviceWorker.ready;
        const sub = (await reg.pushManager.getSubscription()) ?? (await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: urlBase64ToUint8Array(vapidKey!) }));
        const r = await savePushSubscription(sub.toJSON(), deviceName());
        setMsg(r);
        if (r.ok) setStatus("on");
      } catch {
        setMsg({ ok: false, error: "This browser couldn't turn on notifications." });
      }
    });

  const turnOff = () =>
    start(async () => {
      const sub = await (await registration()).pushManager.getSubscription().catch(() => null);
      if (sub) {
        await removePushSubscription(sub.endpoint);
        await sub.unsubscribe().catch(() => {});
      }
      setStatus("off");
      setMsg({ ok: true, message: "Notifications are off for this device" });
    });

  const test = () => start(async () => setMsg(await sendTestPush().catch(() => ({ ok: false as const, error: "Couldn't send. Please try again." }))));

  return (
    <div className="space-y-4">
      {!vapidKey ? (
        <p className="text-sm text-muted">Notifications aren&apos;t set up on this server yet. The times below are saved and will be used once they are.</p>
      ) : status === "unsupported" ? (
        <p className="text-sm text-muted">This browser can&apos;t show notifications from websites. Try Chrome, Edge, Firefox or Safari.</p>
      ) : status === "ios-install" ? (
        <p className="text-sm text-muted">
          On iPhone and iPad, notifications work once the app is on your Home Screen: tap Share, then Add to Home Screen, and open it from there.
        </p>
      ) : status === "blocked" ? (
        <p className="text-sm text-muted">Notifications are blocked for this site. Allow them in your browser&apos;s site settings, then reload this page.</p>
      ) : (
        <div className="flex flex-wrap items-center gap-2">
          {status === "on" ? (
            <>
              <span className="inline-flex items-center gap-1.5 text-sm text-good">
                <Bell className="size-4" /> On for this device
              </span>
              <Button type="button" variant="secondary" disabled={pending} onClick={test}>
                Send a test
              </Button>
              <Button type="button" variant="ghost" disabled={pending} onClick={turnOff}>
                <BellOff className="size-4" /> Turn off
              </Button>
            </>
          ) : (
            <Button type="button" disabled={pending || status === "loading"} onClick={turnOn}>
              <Bell className="size-4" /> Turn on notifications
            </Button>
          )}
          {devices > 0 && status !== "on" && <span className="text-xs text-muted">On for {devices} other {devices === 1 ? "device" : "devices"}</span>}
        </div>
      )}
      <FormMessage state={msg} />

      <form onSubmit={times.onSubmit} className="space-y-3">
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="Morning motivation" hint="A short boost to start the day. Leave empty for none.">
            <input type="time" name="motivation" defaultValue={motivation?.slice(0, 5) ?? ""} className={inputClass} />
          </Field>
          <Field label="Second motivation" hint="Optional, for example after lunch. Leave empty for none.">
            <input type="time" name="motivation2" defaultValue={motivation2?.slice(0, 5) ?? ""} className={inputClass} />
          </Field>
        </div>
        <label className="flex items-start gap-2 text-sm">
          <input type="checkbox" name="briefing" defaultChecked={briefing} className="mt-0.5 size-4 accent-[var(--color-accent)]" />
          <span>
            Morning briefing instead of separate reminders
            <span className="block text-xs text-muted">
              One notification at your morning time with today&apos;s tasks, habits and dates coming up. The habits and Life reminders stop; the end-of-day reminder stays.
            </span>
          </span>
        </label>
        <label className="flex items-start gap-2 text-sm">
          <input type="checkbox" name="smart" defaultChecked={smart} className="mt-0.5 size-4 accent-[var(--color-accent)]" />
          <span>
            Make the morning message about yesterday
            <span className="block text-xs text-muted">
              A well done after a workout, a goal or every habit kept, and a gentle nudge after a slow day. Worked out on our server from your logs; nothing is sent to AI.
            </span>
          </span>
        </label>
        <div className="grid gap-3 sm:grid-cols-3">
          <Field label="End-of-day reminder" hint="To log your day. Skipped once you've checked in. Leave empty for none.">
            <input type="time" name="checkin" defaultValue={checkin?.slice(0, 5) ?? ""} className={inputClass} />
          </Field>
          <Field label="Habits reminder" hint="Lists the habits still left that day. Leave empty for none.">
            <input type="time" name="habits" defaultValue={habits?.slice(0, 5) ?? ""} className={inputClass} />
          </Field>
          <Field label="Life reminder" hint="Renewals, birthdays and people to call, only on days something is coming up.">
            <input type="time" name="life" defaultValue={life?.slice(0, 5) ?? ""} className={inputClass} />
          </Field>
        </div>
        <div className="flex items-center gap-3">
          <SubmitButton pending={times.pending}>Save times</SubmitButton>
          <FormMessage state={times.state} />
        </div>
      </form>
    </div>
  );
}
