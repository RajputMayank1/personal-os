import { describe, expect, it } from "vitest";
import { checkUnlockToken, makeUnlockToken } from "./pin-token";

describe("unlock tokens", () => {
  const exp = Math.floor(Date.now() / 1000) + 60;
  it("accepts its own token for the same user and version", async () => {
    const t = await makeUnlockToken("k", "u1", 7, exp);
    expect(await checkUnlockToken("k", "u1", t)).toBe(true);
    expect(await checkUnlockToken("k", "u1", t, 7)).toBe(true);
  });
  it("refuses another user, key, version, an edit or an old token", async () => {
    const t = await makeUnlockToken("k", "u1", 7, exp);
    expect(await checkUnlockToken("k", "u2", t)).toBe(false);
    expect(await checkUnlockToken("other", "u1", t)).toBe(false);
    expect(await checkUnlockToken("k", "u1", t, 8)).toBe(false);
    expect(await checkUnlockToken("k", "u1", t.replace(`${exp}.`, `${exp + 999}.`))).toBe(false);
    expect(await checkUnlockToken("k", "u1", await makeUnlockToken("k", "u1", 7, 1000))).toBe(false);
    expect(await checkUnlockToken("k", "u1", undefined)).toBe(false);
  });
});
