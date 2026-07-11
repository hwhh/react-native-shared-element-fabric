package com.ijzerenhein.sharedelement;

/** Validation for values entering the native transition from generated props. */
final class RNSharedElementNativeValues {
  private RNSharedElementNativeValues() {}

  static float sanitizeProgress(float candidate, float current) {
    if (!Float.isFinite(candidate)) {
      return Float.isFinite(current) ? clampUnit(current) : 0.0f;
    }
    return clampUnit(candidate);
  }

  static <T> T enumValue(T[] values, int index, T fallback) {
    return index >= 0 && index < values.length ? values[index] : fallback;
  }

  private static float clampUnit(float value) {
    return Math.max(0.0f, Math.min(1.0f, value));
  }
}
