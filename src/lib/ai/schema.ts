/** Turns a JSON Schema (from z.toJSONSchema) into the OpenAPI subset Gemini takes. Pure, unit tested. */
/** Gemini's response schema is an OpenAPI subset: no $schema, nullable instead of type arrays. */
export function toGeminiSchema(s: unknown): Record<string, unknown> {
  const node = s as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  let type = node.type;
  if (Array.isArray(type)) {
    const real = type.filter((t) => t !== "null");
    if (real.length < type.length) out.nullable = true;
    type = real[0];
  }
  if (Array.isArray(node.anyOf)) {
    const real = (node.anyOf as Record<string, unknown>[]).filter((x) => x.type !== "null");
    if (real.length < (node.anyOf as unknown[]).length) out.nullable = true;
    return { ...toGeminiSchema(real[0]), ...out };
  }
  if (type) out.type = type;
  if (node.description) out.description = node.description;
  if (node.enum) out.enum = node.enum;
  if (type === "object" && node.properties) {
    const props = node.properties as Record<string, unknown>;
    out.properties = Object.fromEntries(Object.entries(props).map(([k, v]) => [k, toGeminiSchema(v)]));
    out.propertyOrdering = Object.keys(props);
    if (node.required) out.required = node.required;
  }
  if (type === "array" && node.items) out.items = toGeminiSchema(node.items);
  return out;
}
