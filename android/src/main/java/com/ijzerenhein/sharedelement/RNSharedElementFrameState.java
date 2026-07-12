package com.ijzerenhein.sharedelement;

/**
 * Allocation-stable geometry produced for one transition frame.
 *
 * <p>This class deliberately has no Android dependencies. The transition owns one instance and
 * reuses it for its lifetime; the geometry evaluator mutates the existing rectangles on every
 * frame instead of creating temporary {@code RectF}s on the animation path.</p>
 */
final class RNSharedElementFrameState {
  static final class Rect {
    float left;
    float top;
    float right;
    float bottom;

    Rect set(float left, float top, float right, float bottom) {
      this.left = finiteOrZero(left);
      this.top = finiteOrZero(top);
      this.right = Math.max(this.left, finiteOrZero(right));
      this.bottom = Math.max(this.top, finiteOrZero(bottom));
      return this;
    }

    Rect set(Rect other) {
      return set(other.left, other.top, other.right, other.bottom);
    }

    float width() {
      return right - left;
    }

    float height() {
      return bottom - top;
    }

    private static float finiteOrZero(float value) {
      return Float.isFinite(value) ? value : 0.0f;
    }
  }

  final Rect container = new Rect();
  final Rect startContent = new Rect();
  final Rect endContent = new Rect();

  // Evaluator-owned scratch storage. Keeping it on the long-lived frame state makes the static
  // evaluator thread-safe while retaining a zero-allocation hot path.
  final Rect scratchStart = new Rect();
  final Rect scratchEnd = new Rect();

  boolean clipsContent;
}
