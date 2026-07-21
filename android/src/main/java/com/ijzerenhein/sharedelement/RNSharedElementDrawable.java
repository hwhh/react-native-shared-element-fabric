package com.ijzerenhein.sharedelement;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.DashPathEffect;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PathEffect;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;

import com.facebook.react.uimanager.ThemedReactContext;

/** Allocation-stable drawing primitives for immutable pixels and one shared chrome plane. */
final class RNSharedElementDrawable extends Drawable {
  enum ViewType {
    NONE,
    IMAGE,
    PLAIN,
    GENERIC
  }

  private final Paint mContentPaint =
          new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);
  private final Paint mChromePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Path mChromePath = new Path();
  private final Path mOutlinePath = new Path();
  private final RectF mContainerRect = new RectF();
  private final RectF mContentRect = new RectF();
  private final RectF mBorderRect = new RectF();
  private final float[] mCornerRadii = new float[8];
  private final PathEffect mDashedEffect;
  private final PathEffect mDottedEffect;

  private RNSharedElementContent mContent;
  private RNSharedElementStyle mStyle;
  private int mAlpha = 255;
  private boolean mDrawContent;
  private boolean mDrawChrome;

  RNSharedElementDrawable(ThemedReactContext context) {
    float density = context.getResources().getDisplayMetrics().density;
    mDashedEffect = new DashPathEffect(new float[]{6.0f * density, 4.0f * density}, 0.0f);
    mDottedEffect = new DashPathEffect(new float[]{0.0f, 3.0f * density}, 0.0f);
  }

  ViewType updateContent(
          RNSharedElementContent content,
          RectF contentRect) {
    mContent = content;
    mContentRect.set(contentRect);
    mDrawContent = true;
    mDrawChrome = false;
    invalidateSelf();
    return getViewType(content);
  }

  void updateChrome(
          RNSharedElementStyle style,
          RectF containerRect,
          float alpha) {
    mStyle = style;
    mContainerRect.set(containerRect);
    mDrawContent = false;
    mDrawChrome = true;
    setAlpha(Math.round(Math.max(0.0f, Math.min(1.0f, alpha)) * 255.0f));
  }

  void clearContent() {
    mContent = null;
    mStyle = null;
    mDrawContent = false;
    mDrawChrome = false;
    invalidateSelf();
  }

  static ViewType getViewType(RNSharedElementContent content) {
    if (content == null) return ViewType.NONE;
    switch (content.metadata.kind) {
      case RAW_IMAGE:
      case SNAPSHOT_IMAGE:
        return ViewType.IMAGE;
      case PLAIN:
        return ViewType.PLAIN;
      case SNAPSHOT_VIEW:
        return ViewType.GENERIC;
      case NONE:
      default:
        return ViewType.NONE;
    }
  }

  @Override
  public void draw(Canvas canvas) {
    if (mDrawChrome && mStyle != null) drawBackground(canvas);
    if (mDrawContent && mContent != null) drawCapturedPixels(canvas);
    if (mDrawChrome && mStyle != null) drawBorder(canvas);
  }

  void drawBackground(Canvas canvas) {
    if (mStyle == null || Color.alpha(mStyle.backgroundColor) == 0) return;
    mChromePaint.setStyle(Paint.Style.FILL);
    mChromePaint.setColor(applyDrawableAlpha(mStyle.backgroundColor));
    mChromePaint.setPathEffect(null);
    updateRoundedPath(mChromePath, mContainerRect, 0.0f);
    canvas.drawPath(mChromePath, mChromePaint);
  }

  private void drawCapturedPixels(Canvas canvas) {
    if (mContent.bitmap == null || mContent.bitmap.isRecycled()) return;
    mContentPaint.setAlpha(mAlpha);
    canvas.drawBitmap(mContent.bitmap, null, mContentRect, mContentPaint);
  }

  void drawBorder(Canvas canvas) {
    if (mStyle == null) return;
    float width = mStyle.borderWidth;
    if (width <= 0.0f || Color.alpha(mStyle.borderColor) == 0) return;

    float inset = width * 0.5f;
    mBorderRect.set(mContainerRect);
    mBorderRect.inset(inset, inset);
    if (mBorderRect.width() <= 0.0f || mBorderRect.height() <= 0.0f) return;

    mChromePaint.setStyle(Paint.Style.STROKE);
    mChromePaint.setStrokeWidth(width);
    mChromePaint.setColor(applyDrawableAlpha(mStyle.borderColor));
    if ("dashed".equals(mStyle.borderStyle)) {
      mChromePaint.setStrokeCap(Paint.Cap.BUTT);
      mChromePaint.setPathEffect(mDashedEffect);
    } else if ("dotted".equals(mStyle.borderStyle)) {
      mChromePaint.setStrokeCap(Paint.Cap.ROUND);
      mChromePaint.setPathEffect(mDottedEffect);
    } else {
      mChromePaint.setStrokeCap(Paint.Cap.BUTT);
      mChromePaint.setPathEffect(null);
    }
    updateRoundedPath(mChromePath, mBorderRect, inset);
    canvas.drawPath(mChromePath, mChromePaint);
  }

  private void updateRoundedPath(Path path, RectF bounds, float radiusInset) {
    path.reset();
    mCornerRadii[0] = Math.max(0.0f, mStyle.borderTopLeftRadius - radiusInset);
    mCornerRadii[1] = mCornerRadii[0];
    mCornerRadii[2] = Math.max(0.0f, mStyle.borderTopRightRadius - radiusInset);
    mCornerRadii[3] = mCornerRadii[2];
    mCornerRadii[4] = Math.max(0.0f, mStyle.borderBottomRightRadius - radiusInset);
    mCornerRadii[5] = mCornerRadii[4];
    mCornerRadii[6] = Math.max(0.0f, mStyle.borderBottomLeftRadius - radiusInset);
    mCornerRadii[7] = mCornerRadii[6];
    path.addRoundRect(bounds, mCornerRadii, Path.Direction.CW);
  }

  void updateClipPath(Path path, RectF bounds) {
    updateRoundedPath(path, bounds, 0.0f);
  }

  boolean hasRoundedCorners() {
    return mStyle != null
            && (mStyle.borderTopLeftRadius > 0.0f
                || mStyle.borderTopRightRadius > 0.0f
                || mStyle.borderBottomRightRadius > 0.0f
                || mStyle.borderBottomLeftRadius > 0.0f);
  }

  private int applyDrawableAlpha(int color) {
    return Color.argb(
            (Color.alpha(color) * mAlpha) / 255,
            Color.red(color),
            Color.green(color),
            Color.blue(color));
  }

  @Override
  public void getOutline(Outline outline) {
    if (mStyle == null) {
      outline.setRect(getBounds());
      return;
    }
    updateRoundedPath(mOutlinePath, mContainerRect, 0.0f);
    outline.setConvexPath(mOutlinePath);
  }

  @Override
  public int getOpacity() {
    return PixelFormat.TRANSLUCENT;
  }

  @Override
  public void setColorFilter(ColorFilter colorFilter) {
    mContentPaint.setColorFilter(colorFilter);
    mChromePaint.setColorFilter(colorFilter);
    invalidateSelf();
  }

  @Override
  public void setAlpha(int alpha) {
    if (mAlpha == alpha) return;
    mAlpha = alpha;
    invalidateSelf();
  }

  @Override
  public int getAlpha() {
    return mAlpha;
  }
}
