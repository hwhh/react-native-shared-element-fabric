package com.ijzerenhein.sharedelement;

/** Pure sizing policy for immutable ARGB endpoint captures. */
final class RNSharedElementBitmapBudget {
  static final long MAX_PIXELS = 4_194_304L;
  static final long MAX_ARGB_BYTES = MAX_PIXELS * 4L;

  static final class Size {
    final int width;
    final int height;

    Size(int width, int height) {
      this.width = width;
      this.height = height;
    }

    long pixels() {
      return (long) width * height;
    }
  }

  private RNSharedElementBitmapBudget() {}

  /**
   * Preserves source aspect ratio, never upscales, and limits work to both the rendered endpoint
   * area and the fixed 16 MiB ARGB ownership budget.
   */
  static Size fit(int sourceWidth, int sourceHeight, int renderedWidth, int renderedHeight) {
    if (sourceWidth <= 0 || sourceHeight <= 0) return new Size(0, 0);

    long sourcePixels = (long) sourceWidth * sourceHeight;
    long renderedPixels = renderedWidth > 0 && renderedHeight > 0
        ? (long) renderedWidth * renderedHeight
        : MAX_PIXELS;
    long targetPixels = Math.max(1L, Math.min(sourcePixels, Math.min(renderedPixels, MAX_PIXELS)));
    if (targetPixels == sourcePixels) return new Size(sourceWidth, sourceHeight);

    double scale = Math.sqrt(targetPixels / (double) sourcePixels);
    int width = Math.max(1, (int) Math.floor(sourceWidth * scale));
    int height = Math.max(1, (int) Math.floor(sourceHeight * scale));
    while ((long) width * height > targetPixels) {
      if (width >= height && width > 1) {
        width--;
      } else if (height > 1) {
        height--;
      } else {
        break;
      }
    }
    return new Size(width, height);
  }
}
