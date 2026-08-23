package com.ijzerenhein.sharedelement;

/** Pure sizing policy for immutable ARGB endpoint captures. */
final class RNSharedElementBitmapBudget {
  static final long MAX_PIXELS = 4_194_304L;
  static final long DEFAULT_HIERARCHY_PIXELS = 2_097_152L;
  static final long MAX_ARGB_BYTES = MAX_PIXELS * 4L;

  /**
   * Linear headroom retained for endpoints that grow in flight (a list card
   * expanding into a detail hero). Without it, captures clamped to the
   * rendered size are magnified all flight and land soft, snapping sharp at
   * hand-off. Headroom captures are additionally bounded so one endpoint can
   * never own more than half the absolute pixel budget.
   */
  static final double GROWTH_HEADROOM = 2.0;
  static final long MAX_HEADROOM_PIXELS = MAX_PIXELS / 2L;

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
    return fit(sourceWidth, sourceHeight, renderedWidth, renderedHeight, MAX_PIXELS);
  }

  static Size fit(
      int sourceWidth,
      int sourceHeight,
      int renderedWidth,
      int renderedHeight,
      long requestedMaxPixels) {
    if (sourceWidth <= 0 || sourceHeight <= 0) return new Size(0, 0);

    long maxPixels = requestedMaxPixels > 0
        ? Math.min(requestedMaxPixels, MAX_PIXELS)
        : MAX_PIXELS;
    long sourcePixels = (long) sourceWidth * sourceHeight;
    long renderedPixels = renderedWidth > 0 && renderedHeight > 0
        ? (long) renderedWidth * renderedHeight
        : maxPixels;
    long targetPixels = Math.max(
        1L,
        Math.min(sourcePixels, Math.min(renderedPixels, maxPixels)));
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

  /**
   * Raster-source budget with growth headroom: keeps up to
   * {@code GROWTH_HEADROOM}x linear detail beyond the rendered size when the
   * decoded source already has it, but never upscales a raster (that adds no
   * detail) and never shrinks below what {@link #fit} would keep today.
   */
  static Size fitWithGrowthHeadroom(
      int sourceWidth, int sourceHeight, int renderedWidth, int renderedHeight) {
    if (sourceWidth <= 0 || sourceHeight <= 0) return new Size(0, 0);
    long sourcePixels = (long) sourceWidth * sourceHeight;
    long renderedPixels = renderedWidth > 0 && renderedHeight > 0
        ? (long) renderedWidth * renderedHeight
        : MAX_PIXELS;
    long headroomPixels = (long) Math.min(
        renderedPixels * GROWTH_HEADROOM * GROWTH_HEADROOM,
        (double) MAX_HEADROOM_PIXELS);
    long budgetPixels = Math.min(MAX_PIXELS, Math.max(renderedPixels, headroomPixels));
    long targetPixels = Math.max(1L, Math.min(sourcePixels, budgetPixels));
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

  /**
   * Snapshot re-renders draw the live view into the capture, so unlike raster
   * sources they may supersample. Small endpoints get growth headroom so a
   * magnified flight lands crisp; endpoints at or beyond the headroom bound
   * keep their 1:1 size and the absolute budget clamp.
   */
  static Size fitSnapshot(int viewWidth, int viewHeight) {
    if (viewWidth <= 0 || viewHeight <= 0) return new Size(0, 0);
    long viewPixels = (long) viewWidth * viewHeight;
    long headroomPixels = (long) Math.min(
        viewPixels * GROWTH_HEADROOM * GROWTH_HEADROOM, (double) MAX_HEADROOM_PIXELS);
    long targetPixels = Math.min(MAX_PIXELS, Math.max(viewPixels, headroomPixels));
    if (targetPixels <= viewPixels) {
      return fit(viewWidth, viewHeight, viewWidth, viewHeight);
    }
    double scale = Math.sqrt(targetPixels / (double) viewPixels);
    int width = Math.max(1, (int) Math.floor(viewWidth * scale));
    int height = Math.max(1, (int) Math.floor(viewHeight * scale));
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
