import { describe, expect, it } from "vitest";
import { barcodeCandidates, cleanBarcode, forAmount, parseOffProduct } from "./barcode";

describe("barcodes", () => {
  it("accepts EAN-13, EAN-8 and UPC-A with a good check digit", () => {
    expect(cleanBarcode("3017620422003")).toBe("3017620422003");
    expect(cleanBarcode("96385074")).toBe("96385074");
    expect(cleanBarcode("036000291452")).toBe("036000291452");
    expect(cleanBarcode("3017 6204 2200 3")).toBe("3017620422003");
  });
  it("refuses bad check digits, letters and odd lengths", () => {
    expect(cleanBarcode("3017620422004")).toBeNull();
    expect(cleanBarcode("30176204220a3")).toBeNull();
    expect(cleanBarcode("12345")).toBeNull();
  });
  it("expands UPC-E", () => {
    expect(barcodeCandidates("01234565", "upc_e")).toEqual(["012345000065"]);
    // Typed by hand it could be either, so both are tried.
    expect(barcodeCandidates("01234565")).toEqual(["01234565", "012345000065"]);
    expect(barcodeCandidates("96385074", "ean_8")).toEqual(["96385074"]);
    expect(barcodeCandidates("nope")).toEqual([]);
  });
});

describe("Open Food Facts products", () => {
  const nutella = {
    status: 1,
    product: {
      product_name: "Nutella",
      brands: "Ferrero, Nutella",
      quantity: "400 g",
      serving_size: "15 g",
      serving_quantity: 15,
      nutriments: { "energy-kcal_100g": 539, proteins_100g: 6.3, carbohydrates_100g: 57.5, fat_100g: 30.9 },
    },
  };

  it("reads name, brand, per 100 g and the serving", () => {
    const p = parseOffProduct("3017620422003", nutella)!;
    expect(p).toMatchObject({ name: "Nutella", brand: "Ferrero", unit: "g", serving: { label: "15 g", grams: 15 } });
    expect(p.per100).toEqual({ calories: 539, protein_g: 6.3, carbs_g: 57.5, fat_g: 30.9 });
    expect(forAmount(p, 15)).toEqual({ calories: 81, protein_g: 0.9, carbs_g: 8.6, fat_g: 4.6 });
  });

  it("works out kcal from kJ and spots drinks", () => {
    const p = parseOffProduct("1", { status: 1, product: { product_name: "Cola", quantity: "330 ml", nutriments: { "energy-kj_100g": 180 } } })!;
    expect(p.per100.calories).toBe(43);
    expect(p.unit).toBe("ml");
    expect(p.serving).toBeNull();
  });

  it("returns null when the product is missing or has no energy", () => {
    expect(parseOffProduct("1", { status: 0 })).toBeNull();
    expect(parseOffProduct("1", { status: 1, product: { product_name: "Mystery", nutriments: {} } })).toBeNull();
    expect(parseOffProduct("1", null)).toBeNull();
  });
});
