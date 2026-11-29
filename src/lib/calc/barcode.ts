/**
 * Barcodes and Open Food Facts products. Pure, so it can be tested.
 * Open Food Facts gives nutrition per 100 g (or 100 ml) and, when the packet
 * says, per serving.
 */

/** EAN-8, UPC-A (12), EAN-13 and GTIN-14: digits only, with a valid check digit. */
export function cleanBarcode(raw: string): string | null {
  const code = raw.replace(/[\s-]/g, "");
  if (!/^\d+$/.test(code) || ![8, 12, 13, 14].includes(code.length)) return null;
  const digits = code.split("").map(Number);
  const check = digits.pop()!;
  // From the right, weights go 3, 1, 3, 1...
  const sum = digits.reverse().reduce((s, d, i) => s + d * (i % 2 === 0 ? 3 : 1), 0);
  return (10 - (sum % 10)) % 10 === check ? code : null;
}

/** UPC-E (6 digits between a 0 and a check digit) as the UPC-A it stands for. */
export function expandUpcE(code: string): string | null {
  if (!/^[01]\d{7}$/.test(code)) return null;
  const [ns, d, check] = [code[0], code.slice(1, 7), code[7]];
  const last = Number(d[5]);
  const body =
    last <= 2 ? `${d.slice(0, 2)}${last}0000${d.slice(2, 5)}` : last === 3 ? `${d.slice(0, 3)}00000${d.slice(3, 5)}` : last === 4 ? `${d.slice(0, 4)}00000${d[4]}` : `${d.slice(0, 5)}0000${last}`;
  return cleanBarcode(`${ns}${body}${check}`);
}

/**
 * The codes to look up for what a scanner or a person gives, best first. An
 * 8-digit code can be an EAN-8 or a UPC-E; the scanner says which, a person can't.
 */
export function barcodeCandidates(raw: string, format?: string): string[] {
  const code = raw.replace(/[\s-]/g, "");
  if (format === "upc_e") return [expandUpcE(code)].filter((c): c is string => !!c);
  return [cleanBarcode(code), code.length === 8 ? expandUpcE(code) : null].filter((c, i, a): c is string => !!c && a.indexOf(c) === i);
}

export interface Per {
  calories: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
}

export interface BarcodeProduct {
  code: string;
  name: string;
  brand: string | null;
  /** "per 100 g" or "per 100 ml". */
  unit: "g" | "ml";
  per100: Per;
  /** The packet's serving, when it gives one. */
  serving: { label: string; grams: number } | null;
}

const num = (v: unknown): number | null => {
  const n = typeof v === "string" ? Number.parseFloat(v) : typeof v === "number" ? v : NaN;
  return Number.isFinite(n) && n >= 0 ? n : null;
};
const round1 = (n: number) => Math.round(n * 10) / 10;

/** The bits of an Open Food Facts v2 product response we use, or null if there's no usable product. */
export function parseOffProduct(code: string, json: unknown): BarcodeProduct | null {
  if (!json || typeof json !== "object") return null;
  const j = json as { status?: unknown; product?: Record<string, unknown> };
  const p = j.product;
  if (!p || j.status === 0) return null;
  const n = (p.nutriments ?? {}) as Record<string, unknown>;
  let kcal = num(n["energy-kcal_100g"]);
  if (kcal == null) {
    const kj = num(n["energy-kj_100g"]) ?? num(n["energy_100g"]);
    if (kj != null) kcal = kj / 4.184;
  }
  if (kcal == null) return null;
  const name = [p.product_name, p.product_name_en, p.generic_name].find((x): x is string => typeof x === "string" && x.trim().length > 0)?.trim();
  if (!name) return null;
  const brand = typeof p.brands === "string" && p.brands.trim() ? p.brands.split(",")[0].trim() : null;
  const unit = /ml|cl|\bl\b|litre|liter/i.test(String(p.quantity ?? "")) || p.nutrition_data_per === "100ml" ? "ml" : "g";
  const grams = num(p.serving_quantity);
  const label = typeof p.serving_size === "string" ? p.serving_size.trim().slice(0, 40) : "";
  return {
    code,
    name: name.slice(0, 60),
    brand: brand ? brand.slice(0, 40) : null,
    unit,
    per100: {
      calories: Math.round(kcal),
      protein_g: round1(num(n.proteins_100g) ?? 0),
      carbs_g: round1(num(n.carbohydrates_100g) ?? 0),
      fat_g: round1(num(n.fat_100g) ?? 0),
    },
    serving: grams && grams > 0 && grams <= 2000 ? { label: label || `${grams} ${unit}`, grams } : null,
  };
}

/** Nutrition for an amount in grams (or ml). */
export function forAmount(p: Pick<BarcodeProduct, "per100">, grams: number): Per {
  const f = Math.max(0, grams) / 100;
  return {
    calories: Math.round(p.per100.calories * f),
    protein_g: round1(p.per100.protein_g * f),
    carbs_g: round1(p.per100.carbs_g * f),
    fat_g: round1(p.per100.fat_g * f),
  };
}
