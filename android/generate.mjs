// Writes the Android project for the Play app into android/project, from
// twa-manifest.json. Run by .github/workflows/android.yml; no Android Studio needed.
//
//   APP_HOST      your live domain, e.g. personal-os.vercel.app (no https://)
//   ICONS_BASE    where to read the icons from (the workflow serves ../public locally)
//   VERSION_CODE  whole number, higher than the last upload to Play
//   VERSION_NAME  shown to people on the store page, e.g. 1.0.3
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { TwaGenerator, TwaManifest, ConsoleLog } from "@bubblewrap/core";

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.join(here, "project");

const host = (process.env.APP_HOST ?? "").trim().replace(/^https?:\/\//, "").replace(/\/.*$/, "");
if (!host || host === "YOUR-DOMAIN") {
  console.error("APP_HOST is not set. Add a repository variable named APP_HOST with your site's domain, e.g. personal-os.vercel.app");
  process.exit(1);
}
const icons = (process.env.ICONS_BASE || `https://${host}`).replace(/\/$/, "");
const code = Number(process.env.VERSION_CODE || 1);
if (!Number.isInteger(code) || code < 1) {
  console.error(`VERSION_CODE must be a whole number of 1 or more, got "${process.env.VERSION_CODE}"`);
  process.exit(1);
}

const raw = fs.readFileSync(path.join(here, "twa-manifest.json"), "utf8").replaceAll("ICONS/", `${icons}/`).replaceAll("SITE/", `https://${host}/`);
const json = JSON.parse(raw);
json.host = host;
json.appVersionCode = code;
if (process.env.VERSION_NAME) json.appVersion = process.env.VERSION_NAME;
// Lets "Clear data"/"Manage space" and links open the right site.
json.fullScopeUrl = `https://${host}/`;

const manifest = new TwaManifest(json);
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
await new TwaGenerator().createTwaProject(out, manifest, new ConsoleLog("generate"));
// Bubblewrap's own tools expect this next to the project.
await manifest.saveToFile(path.join(out, "twa-manifest.json"));
console.log(`Android project for https://${host} written to ${path.relative(process.cwd(), out)} (version ${json.appVersion}, code ${code})`);
