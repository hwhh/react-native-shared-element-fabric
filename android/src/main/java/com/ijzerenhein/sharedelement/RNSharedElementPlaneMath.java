package com.ijzerenhein.sharedelement;

/** Pure opacity policy for the chrome plane and two captured-pixel planes. */
final class RNSharedElementPlaneMath {
  private RNSharedElementPlaneMath() {}

  static float chromeOpacity(
      RNSharedElementAnimation animation,
      float progress,
      boolean startIncludesChrome,
      boolean endIncludesChrome,
      boolean moveUsesEndContent) {
    float position = unit(progress);
    switch (animation) {
      case MOVE:
        return (moveUsesEndContent ? endIncludesChrome : startIncludesChrome)
            ? 0.0f
            : 1.0f;
      case FADE_IN:
        return endIncludesChrome ? 0.0f : position;
      case FADE_OUT:
        return startIncludesChrome ? 0.0f : 1.0f - position;
      case FADE:
      default:
        if (startIncludesChrome && endIncludesChrome) return 0.0f;
        if (startIncludesChrome) return position;
        if (endIncludesChrome) return 1.0f - position;
        return 1.0f;
    }
  }

  static float startContentOpacity(
      RNSharedElementAnimation animation,
      RNSharedElementResize resize,
      float progress,
      boolean startOpaque,
      boolean endOpaque,
      boolean sameCoverageRegion) {
    float position = unit(progress);
    switch (animation) {
      case FADE_IN:
        return 0.0f;
      case FADE_OUT:
        return 1.0f - position;
      case FADE:
        return converging(resize) && startOpaque && endOpaque && sameCoverageRegion
            ? 1.0f
            : 1.0f - position;
      case MOVE:
      default:
        return 1.0f;
    }
  }

  static float endContentOpacity(RNSharedElementAnimation animation, float progress) {
    float position = unit(progress);
    return animation == RNSharedElementAnimation.FADE
            || animation == RNSharedElementAnimation.FADE_IN
        ? position
        : 0.0f;
  }

  static float shadowOpacity(RNSharedElementAnimation animation, float progress) {
    float position = unit(progress);
    if (animation == RNSharedElementAnimation.FADE_IN) return position;
    if (animation == RNSharedElementAnimation.FADE_OUT) return 1.0f - position;
    return 1.0f;
  }

  private static boolean converging(RNSharedElementResize resize) {
    return resize == RNSharedElementResize.AUTO || resize == RNSharedElementResize.STRETCH;
  }

  private static float unit(float value) {
    if (!Float.isFinite(value)) return 0.0f;
    return Math.max(0.0f, Math.min(1.0f, value));
  }
}
