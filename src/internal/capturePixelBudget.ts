export const MAX_HIERARCHY_CAPTURE_PIXEL_BUDGET = 4_194_304;

export function normalizeHierarchyCapturePixelBudget(value: unknown): number {
  if (typeof value !== "number" || !Number.isFinite(value) || value <= 0) {
    return 0;
  }
  return Math.min(MAX_HIERARCHY_CAPTURE_PIXEL_BUDGET, Math.floor(value));
}
