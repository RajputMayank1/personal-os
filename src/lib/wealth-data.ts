import type { SupabaseClient } from "@supabase/supabase-js";
import { accountBalances } from "@/lib/calc/finance";
import { netWorth, type Asset, type Debt, type SavingsGoal } from "@/lib/calc/wealth";
import type { Account, Transaction } from "@/lib/types";

export async function getSavingsAndDebts(supabase: SupabaseClient, userId: string) {
  const [{ data: goals }, { data: debts }] = await Promise.all([
    supabase.from("savings_goals").select("id,name,emoji,target_amount,saved_amount,target_date,done_at").eq("user_id", userId).order("done_at", { nullsFirst: true }).order("target_date", { nullsFirst: false }).order("created_at"),
    supabase.from("debts").select("id,name,kind,balance,interest_rate,min_payment,note").eq("user_id", userId).order("created_at"),
  ]);
  return { goals: (goals ?? []) as SavingsGoal[], debts: (debts ?? []) as Debt[] };
}

/** Today's net worth from accounts, other assets and debts; saves this month's figure for the history. */
export async function getNetWorth(supabase: SupabaseClient, userId: string, today: string) {
  const [{ data: accounts }, { data: txs }, { data: assets }, { debts }, { data: history }] = await Promise.all([
    supabase.from("accounts").select("*").eq("archived", false).order("created_at"),
    supabase.from("transactions").select("amount,type,account_id,to_account_id").is("deleted_at", null),
    supabase.from("assets").select("id,name,kind,value,updated_on").eq("user_id", userId).order("value", { ascending: false }),
    getSavingsAndDebts(supabase, userId),
    supabase.from("net_worth_snapshots").select("month,assets,liabilities").eq("user_id", userId).order("month").limit(36),
  ]);
  const accts = (accounts ?? []) as Account[];
  const balances = accountBalances(accts, (txs ?? []) as Transaction[]);
  const accountRows = accts.map((a) => ({ id: a.id, name: a.name, type: a.type, balance: balances.get(a.id) ?? 0 }));
  const nw = netWorth(accountRows.map((a) => a.balance), (assets ?? []) as Asset[], debts);
  const month = `${today.slice(0, 7)}-01`;
  const hasAnything = accts.length > 0 || (assets ?? []).length > 0 || debts.length > 0;
  if (hasAnything) await supabase.from("net_worth_snapshots").upsert({ user_id: userId, month, assets: nw.assets, liabilities: nw.liabilities });
  const past = ((history ?? []) as { month: string; assets: string; liabilities: string }[]).filter((h) => h.month !== month).map((h) => ({ month: h.month, net: Number(h.assets) - Number(h.liabilities) }));
  const series = hasAnything ? [...past, { month, net: nw.net }] : past;
  return { net: nw.net, owned: nw.assets, owed: nw.liabilities, accounts: accountRows, assets: (assets ?? []) as Asset[], debts, series };
}
