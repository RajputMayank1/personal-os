/**
 * Signed unlock cookies for the privacy PIN. Web Crypto only, so the same code
 * runs in middleware (edge) and on the server.
 */
export const UNLOCK_COOKIE = "pos_unlock";
/** Says this device's account has a PIN, so middleware can lock without asking the database. */
export const PIN_HINT_COOKIE = "pos_pin";

/** The server-side key unlock cookies are signed with. */
export function pinSecret(): string | null {
  return process.env.PIN_LOCK_SECRET || process.env.SUPABASE_SERVICE_ROLE_KEY || null;
}

const enc = new TextEncoder();

async function hmac(key: string, msg: string): Promise<string> {
  const k = await crypto.subtle.importKey("raw", enc.encode(key), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(msg)));
  let s = "";
  for (const b of sig) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** `exp.version.signature`: valid for this user until exp (seconds), for this version of their PIN. */
export async function makeUnlockToken(key: string, userId: string, version: number, exp: number): Promise<string> {
  return `${exp}.${version}.${await hmac(key, `pin-unlock.${userId}.${version}.${exp}`)}`;
}

/**
 * Checks a token's signature and expiry. With `version`, it must also match the
 * current PIN version (middleware doesn't know it; the layout checks that too).
 */
export async function checkUnlockToken(key: string, userId: string, token: string | undefined, version?: number): Promise<boolean> {
  const [expText, verText, sig] = (token ?? "").split(".");
  const exp = Number(expText);
  const ver = Number(verText);
  if (!sig || !Number.isFinite(exp) || !Number.isFinite(ver) || exp < Date.now() / 1000) return false;
  if (version !== undefined && ver !== version) return false;
  const want = await hmac(key, `pin-unlock.${userId}.${ver}.${exp}`);
  if (want.length !== sig.length) return false;
  let diff = 0;
  for (let i = 0; i < want.length; i++) diff |= want.charCodeAt(i) ^ sig.charCodeAt(i);
  return diff === 0;
}
