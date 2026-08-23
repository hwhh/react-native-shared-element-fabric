package com.ijzerenhein.sharedelement;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageView;

import androidx.annotation.Nullable;

import com.facebook.drawee.drawable.ArrayDrawable;
import com.facebook.drawee.drawable.DrawableParent;
import com.facebook.drawee.drawable.OrientedDrawable;
import com.facebook.drawee.drawable.RoundedBitmapDrawable;
import com.facebook.drawee.interfaces.DraweeController;
import com.facebook.drawee.view.GenericDraweeView;
import com.facebook.drawee.drawable.ScalingUtils.ScaleType;
import com.facebook.react.views.image.ReactImageView;
import com.facebook.react.views.view.ReactViewGroup;

/**
 * Immutable, session-owned pixels and metadata.
 *
 * <p>No source {@link View} or {@link Drawable} escapes capture. The transition renderer can
 * therefore draw every frame without traversing or mutating the live endpoint hierarchy.</p>
 */
final class RNSharedElementContent {
  final Bitmap bitmap;
  final int width;
  final int height;
  final RNSharedElementContentMetadata metadata;
  final boolean opaque;
  private boolean released;

  private RNSharedElementContent(
          @Nullable Bitmap bitmap,
          int width,
          int height,
          RNSharedElementContentMetadata metadata,
          boolean opaque) {
    this.bitmap = bitmap;
    this.width = Math.max(0, width);
    this.height = Math.max(0, height);
    this.metadata = metadata;
    this.opaque = opaque;
  }

  @Nullable
  static RNSharedElementContent capture(
          View view,
          RNSharedElementStyle style,
          RNSharedElementCaptureMode captureMode,
          int hierarchyCapturePixelBudget) {
    if (!hasDimensions(view)) return null;
    if (captureMode == RNSharedElementCaptureMode.CHROME) {
      // Geometry and metadata remain valid, but the content plane owns no
      // bitmap. Background, border, radius, opacity, and elevation stay on the
      // transition's interpolated chrome surface.
      return new RNSharedElementContent(
              null,
              view.getWidth(),
              view.getHeight(),
              RNSharedElementContentMetadata.plain(),
              false);
    }
    if (!isReady(view, captureMode)) return null;
    if (captureMode == RNSharedElementCaptureMode.HIERARCHY) {
      return captureSnapshot(
              view,
              RNSharedElementContentMetadata.leafSnapshot(),
              false,
              hierarchyCapturePixelBudget);
    }

    if (view instanceof ReactImageView || view instanceof GenericDraweeView) {
      RNSharedElementContent rawImage = captureRawDrawee((GenericDraweeView) view);
      return rawImage != null
              ? rawImage
              : captureSnapshot(view, RNSharedElementContentMetadata.snapshotImage());
    }
    if (view instanceof ImageView) {
      RNSharedElementContent rawImage = captureRawImage((ImageView) view);
      return rawImage != null
              ? rawImage
              : captureSnapshot(view, RNSharedElementContentMetadata.snapshotImage());
    }
    if (view instanceof ReactViewGroup && ((ReactViewGroup) view).getChildCount() == 0) {
      return new RNSharedElementContent(
              null,
              view.getWidth(),
              view.getHeight(),
              style != null && style.isVisible()
                      ? RNSharedElementContentMetadata.plain()
                      : RNSharedElementContentMetadata.none(),
              false);
    }
    if (view instanceof ViewGroup && ((ViewGroup) view).getChildCount() > 0) {
      return captureCompositeContent((ViewGroup) view);
    }
    return captureSnapshot(view, RNSharedElementContentMetadata.leafSnapshot());
  }

  static boolean isReady(
          View view,
          RNSharedElementCaptureMode captureMode) {
    if (!hasDimensions(view)) return false;
    if (captureMode == RNSharedElementCaptureMode.CHROME) return true;
    if (view instanceof GenericDraweeView) {
      GenericDraweeView draweeView = (GenericDraweeView) view;
      DraweeController controller = draweeView.getController();
      return controller != null && draweeView.getHierarchy().hasImage();
    }
    if (view instanceof ImageView) {
      Drawable drawable = ((ImageView) view).getDrawable();
      return drawable != null
              && drawable.getIntrinsicWidth() > 0
              && drawable.getIntrinsicHeight() > 0;
    }
    return true;
  }

  private static boolean hasDimensions(View view) {
    return view != null && view.getWidth() > 0 && view.getHeight() > 0;
  }

  String getContentType() {
    return metadata.kind.eventValue;
  }

  static RNSharedElementGeometry.ContentMode getContentMode(ScaleType scaleType) {
    if (scaleType == ScaleType.FIT_CENTER) {
      return RNSharedElementGeometry.ContentMode.CONTAIN;
    }
    if (scaleType == ScaleType.CENTER_CROP || scaleType == ScaleType.FOCUS_CROP) {
      return RNSharedElementGeometry.ContentMode.COVER;
    }
    if (scaleType == ScaleType.CENTER || scaleType == ScaleType.CENTER_INSIDE) {
      return RNSharedElementGeometry.ContentMode.CENTER_INSIDE;
    }
    return RNSharedElementGeometry.ContentMode.STRETCH;
  }

  void release() {
    if (released) return;
    released = true;
    if (bitmap != null && !bitmap.isRecycled()) bitmap.recycle();
  }

  @Nullable
  private static RNSharedElementContent captureRawImage(ImageView imageView) {
    Drawable drawable = imageView.getDrawable();
    if (drawable == null) return null;
    int width = drawable.getIntrinsicWidth();
    int height = drawable.getIntrinsicHeight();
    if (width <= 0 || height <= 0) return null;
    // Raw extraction is safe only when it is semantically identical to the mounted pixels.
    // Applied tint/filter/alpha, MATRIX transforms, and custom drawable draw methods belong in
    // the immutable view snapshot fallback instead of being silently discarded.
    if (!(drawable instanceof BitmapDrawable)
            || imageView.getColorFilter() != null
            || imageView.getImageTintList() != null
            || drawable.getColorFilter() != null
            || drawable.getAlpha() != 255
            || imageView.getScaleType() == ImageView.ScaleType.MATRIX) {
      return null;
    }
    Bitmap source = ((BitmapDrawable) drawable).getBitmap();
    return captureOwnedRawBitmap(
            source,
            width,
            height,
            imageView.getWidth(),
            imageView.getHeight());
  }

  @Nullable
  private static RNSharedElementContent captureRawDrawee(GenericDraweeView draweeView) {
    Drawable topLevelDrawable = draweeView.getHierarchy().getTopLevelDrawable();
    if (hasVisualEffect(topLevelDrawable, 0)) {
      return null;
    }
    Bitmap source = findDraweeActualBitmap(topLevelDrawable);
    return source == null
            ? null
            : captureOwnedRawBitmap(
                    source,
                    source.getWidth(),
                    source.getHeight(),
                    draweeView.getWidth(),
                    draweeView.getHeight());
  }

  @Nullable
  private static RNSharedElementContent captureOwnedRawBitmap(
          @Nullable Bitmap source,
          int intrinsicWidth,
          int intrinsicHeight,
          int renderedWidth,
          int renderedHeight) {
    if (source == null || source.isRecycled()) return null;
    Bitmap ownedBitmap = null;
    try {
      RNSharedElementBitmapBudget.Size captureSize =
              RNSharedElementBitmapBudget.fitWithGrowthHeadroom(
                      source.getWidth(),
                      source.getHeight(),
                      renderedWidth,
                      renderedHeight);
      // The source owner may recycle or mutate its bitmap. Create exactly one bounded private
      // allocation; no source-sized intermediate is ever materialized.
      ownedBitmap = captureSize.width == source.getWidth()
              && captureSize.height == source.getHeight()
              ? source.copy(Bitmap.Config.ARGB_8888, false)
              : Bitmap.createScaledBitmap(
                      source,
                      captureSize.width,
                      captureSize.height,
                      true);
      if (ownedBitmap == source) return null;
      if (ownedBitmap == null) return null;
      boolean opaque = !source.hasAlpha();
      return new RNSharedElementContent(
              ownedBitmap,
              intrinsicWidth,
              intrinsicHeight,
              RNSharedElementContentMetadata.rawImage(),
              opaque);
    } catch (RuntimeException | OutOfMemoryError error) {
      if (ownedBitmap != null && ownedBitmap != source && !ownedBitmap.isRecycled()) {
        ownedBitmap.recycle();
      }
      return null;
    }
  }

  @Nullable
  private static Bitmap findDraweeActualBitmap(@Nullable Drawable topLevelDrawable) {
    Drawable current = topLevelDrawable;
    for (int depth = 0; current != null && depth <= 16; depth++) {
      if (current instanceof OrientedDrawable) return null;
      if (current instanceof ArrayDrawable) {
        ArrayDrawable hierarchyLayers = (ArrayDrawable) current;
        // GenericDraweeHierarchy's stable public behavior is backed by background,
        // placeholder, then actual-image branches. Select only the actual branch so a large
        // placeholder bitmap can never masquerade as endpoint content.
        if (hierarchyLayers.getNumberOfLayers() <= 2) return null;
        return findLargestSafeBitmap(hierarchyLayers.getDrawable(2), depth + 1);
      }
      if (!(current instanceof DrawableParent)) return null;
      current = ((DrawableParent) current).getDrawable();
    }
    return null;
  }

  @Nullable
  private static RNSharedElementContent captureSnapshot(
          View view,
          RNSharedElementContentMetadata metadata) {
    return captureSnapshot(view, metadata, true);
  }

  @Nullable
  private static RNSharedElementContent captureSnapshot(
          View view,
          RNSharedElementContentMetadata metadata,
          boolean growthHeadroom) {
    return captureSnapshot(view, metadata, growthHeadroom, 0);
  }

  @Nullable
  private static RNSharedElementContent captureSnapshot(
          View view,
          RNSharedElementContentMetadata metadata,
          boolean growthHeadroom,
          int hierarchyCapturePixelBudget) {
    int width = view.getWidth();
    int height = view.getHeight();
    // Element endpoints get growth headroom (magnified flights land crisp);
    // hierarchy/backdrop captures never magnify and stay 1:1.
    RNSharedElementBitmapBudget.Size captureSize = growthHeadroom
            ? RNSharedElementBitmapBudget.fitSnapshot(width, height)
            : RNSharedElementBitmapBudget.fit(
                    width,
                    height,
                    width,
                    height,
                    hierarchyCapturePixelBudget > 0
                            ? hierarchyCapturePixelBudget
                            : RNSharedElementBitmapBudget.DEFAULT_HIERARCHY_PIXELS);
    Bitmap bitmap = createBitmap(captureSize.width, captureSize.height);
    if (bitmap == null) return null;
    try {
      Canvas canvas = new Canvas(bitmap);
      canvas.scale(
              captureSize.width / (float) width,
              captureSize.height / (float) height);
      view.draw(canvas);
      boolean opaque = view.isOpaque();
      if (opaque) bitmap.setHasAlpha(false);
      return new RNSharedElementContent(bitmap, width, height, metadata, opaque);
    } catch (RuntimeException | OutOfMemoryError error) {
      bitmap.recycle();
      return null;
    }
  }

  @Nullable
  private static RNSharedElementContent captureCompositeContent(ViewGroup viewGroup) {
    int width = viewGroup.getWidth();
    int height = viewGroup.getHeight();
    // Generic/custom containers and elevated children have inseparable parent drawing semantics
    // (custom draw order, foregrounds, or platform shadows). Preserve those exactly as one baked
    // snapshot; ordinary React containers keep their chrome on the dedicated transition plane.
    if (!(viewGroup instanceof ReactViewGroup)
            || viewGroup.getForeground() != null
            || RNSharedElementClipping.hasNonVisibleOverflow(
                ((ReactViewGroup) viewGroup).getOverflow())
            || viewGroup.getClipBounds() != null
            || viewGroup.getLayoutTransition() != null
            || hasInseparableChild(viewGroup)) {
      return captureSnapshot(viewGroup, RNSharedElementContentMetadata.leafSnapshot());
    }

    RNSharedElementBitmapBudget.Size captureSize =
            RNSharedElementBitmapBudget.fitSnapshot(width, height);
    Bitmap bitmap = createBitmap(captureSize.width, captureSize.height);
    if (bitmap == null) return null;
    try {
      Canvas canvas = new Canvas(bitmap);
      canvas.scale(
              captureSize.width / (float) width,
              captureSize.height / (float) height);
      if (viewGroup.getClipChildren() && viewGroup.getClipToPadding()) {
        canvas.clipRect(
                viewGroup.getPaddingLeft(),
                viewGroup.getPaddingTop(),
                width - viewGroup.getPaddingRight(),
                height - viewGroup.getPaddingBottom());
      }
      for (int index = 0; index < viewGroup.getChildCount(); index++) {
        View child = viewGroup.getChildAt(index);
        if (child.getVisibility() != View.VISIBLE) continue;
        int saveCount = canvas.save();
        canvas.translate(
                child.getLeft() - viewGroup.getScrollX(),
                child.getTop() - viewGroup.getScrollY());
        canvas.concat(child.getMatrix());
        child.draw(canvas);
        canvas.restoreToCount(saveCount);
      }
      return new RNSharedElementContent(
              bitmap,
              width,
              height,
              RNSharedElementContentMetadata.compositeContent(),
              false);
    } catch (RuntimeException | OutOfMemoryError error) {
      bitmap.recycle();
      return null;
    }
  }

  private static boolean hasInseparableChild(ViewGroup viewGroup) {
    for (int index = 0; index < viewGroup.getChildCount(); index++) {
      View child = viewGroup.getChildAt(index);
      if (child.getElevation() != 0.0f
              || child.getTranslationZ() != 0.0f
              || child.getAlpha() != 1.0f
              || !child.getMatrix().isIdentity()
              || child.getAnimation() != null
              || child.getParent() != viewGroup
              || !child.isAttachedToWindow()) {
        return true;
      }
    }
    return false;
  }

  @Nullable
  private static Bitmap findLargestSafeBitmap(@Nullable Drawable drawable, int depth) {
    if (drawable == null || depth > 16 || drawable instanceof OrientedDrawable) return null;
    if (drawable instanceof BitmapDrawable) {
      return ((BitmapDrawable) drawable).getBitmap();
    }
    if (drawable instanceof RoundedBitmapDrawable) {
      return ((RoundedBitmapDrawable) drawable).getBitmap();
    }
    if (drawable instanceof ArrayDrawable) {
      ArrayDrawable layers = (ArrayDrawable) drawable;
      Bitmap largest = null;
      for (int index = 0; index < layers.getNumberOfLayers(); index++) {
        Bitmap candidate = findLargestSafeBitmap(layers.getDrawable(index), depth + 1);
        if (candidate != null && (largest == null
                || ((long) candidate.getWidth() * candidate.getHeight())
                > ((long) largest.getWidth() * largest.getHeight()))) {
          largest = candidate;
        }
      }
      return largest;
    }
    if (drawable instanceof DrawableParent) {
      return findLargestSafeBitmap(((DrawableParent) drawable).getDrawable(), depth + 1);
    }
    return null;
  }

  private static boolean hasVisualEffect(@Nullable Drawable drawable, int depth) {
    if (drawable == null || depth > 16) return false;
    if (drawable.getColorFilter() != null || drawable.getAlpha() != 255) return true;
    if (drawable instanceof ArrayDrawable) {
      ArrayDrawable layers = (ArrayDrawable) drawable;
      for (int index = 0; index < layers.getNumberOfLayers(); index++) {
        if (hasVisualEffect(layers.getDrawable(index), depth + 1)) return true;
      }
      return false;
    }
    return drawable instanceof DrawableParent
            && hasVisualEffect(((DrawableParent) drawable).getDrawable(), depth + 1);
  }

  @Nullable
  private static Bitmap createBitmap(int width, int height) {
    try {
      return Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
    } catch (IllegalArgumentException | OutOfMemoryError error) {
      return null;
    }
  }

}
