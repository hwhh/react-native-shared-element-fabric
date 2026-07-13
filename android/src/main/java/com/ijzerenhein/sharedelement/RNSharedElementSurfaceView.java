package com.ijzerenhein.sharedelement;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Path;
import android.graphics.RectF;
import android.os.Build;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;

import com.facebook.react.uimanager.ThemedReactContext;

/** One shadow/chrome surface containing two pixel-only endpoint planes. */
final class RNSharedElementSurfaceView extends ViewGroup {
  private final RNSharedElementDrawable chromeDrawable;
  private final RNSharedElementView startView;
  private final RNSharedElementView endView;
  private final RectF surfaceLayout = new RectF();
  private final RectF containerLayout = new RectF();
  private final RectF startContentLayout = new RectF();
  private final RectF endContentLayout = new RectF();
  private final Path contentClipPath = new Path();
  private boolean clipsContent;

  RNSharedElementSurfaceView(ThemedReactContext context) {
    super(context);
    setClipChildren(false);
    setClipToPadding(false);
    setWillNotDraw(true);
    chromeDrawable = new RNSharedElementDrawable(context);
    startView = new RNSharedElementView(context);
    endView = new RNSharedElementView(context);
    addView(startView);
    addView(endView);
    setVisibility(INVISIBLE);
    setOutlineProvider(new ViewOutlineProvider() {
      @Override
      public void getOutline(View view, Outline outline) {
        chromeDrawable.getOutline(outline);
      }
    });
  }

  @Override
  protected void onLayout(boolean changed, int left, int top, int right, int bottom) {
    // Native frame updates lay out both renderer children directly.
  }

  @Override
  public boolean hasOverlappingRendering() {
    // When interpolated endpoint opacity is below one, Android must composite the complete
    // surface once; applying alpha independently to overlapping chrome/content is incorrect.
    return true;
  }

  void update(
      RectF absoluteContainer,
      RectF absoluteHost,
      RectF absoluteStartContent,
      RectF absoluteEndContent,
      boolean clipsContent,
      RNSharedElementStyle style,
      float chromeOpacity,
      float shadowOpacity,
      RNSharedElementContent startContent,
      RNSharedElementContent endContent,
      float startOpacity,
      float endOpacity) {
    surfaceLayout.set(absoluteContainer);
    if (!clipsContent) {
      if (startContent != null) surfaceLayout.union(absoluteStartContent);
      if (endContent != null) surfaceLayout.union(absoluteEndContent);
    }

    int width = (int) Math.ceil(Math.max(0.0f, surfaceLayout.width()));
    int height = (int) Math.ceil(Math.max(0.0f, surfaceLayout.height()));
    layout(0, 0, width, height);
    setTranslationX(surfaceLayout.left - absoluteHost.left);
    setTranslationY(surfaceLayout.top - absoluteHost.top);

    containerLayout.set(absoluteContainer);
    containerLayout.offset(-surfaceLayout.left, -surfaceLayout.top);
    startContentLayout.set(absoluteStartContent);
    startContentLayout.offset(-surfaceLayout.left, -surfaceLayout.top);
    endContentLayout.set(absoluteEndContent);
    endContentLayout.offset(-surfaceLayout.left, -surfaceLayout.top);
    this.clipsContent = clipsContent;

    chromeDrawable.updateChrome(style, containerLayout, chromeOpacity);
    startView.updateContent(startContentLayout, startContent, startOpacity);
    endView.updateContent(endContentLayout, endContent, endOpacity);
    setAlpha(Math.max(0.0f, Math.min(1.0f, style.opacity)));
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
      int shadowColor = Color.argb(
          Math.round(Math.max(0.0f, Math.min(1.0f, shadowOpacity)) * 255.0f),
          0,
          0,
          0);
      setElevation(style.elevation);
      setOutlineAmbientShadowColor(shadowColor);
      setOutlineSpotShadowColor(shadowColor);
    } else {
      // Pre-P has no shadow-color alpha API. Scaling elevation is the least surprising bounded
      // fallback and avoids leaving a detached shadow at fade-in/out endpoints.
      setElevation(style.elevation * shadowOpacity);
    }
    invalidateOutline();
    invalidate();
  }

  void reset() {
    startView.reset();
    endView.reset();
    chromeDrawable.clearContent();
    clipsContent = false;
    setAlpha(0.0f);
    setElevation(0.0f);
    setVisibility(INVISIBLE);
    invalidate();
  }

  void setRendererVisible(boolean visible) {
    setVisibility(visible ? VISIBLE : INVISIBLE);
  }

  @Override
  protected void dispatchDraw(Canvas canvas) {
    chromeDrawable.drawBackground(canvas);
    int saveCount = canvas.save();
    if (clipsContent) {
      chromeDrawable.updateClipPath(contentClipPath, containerLayout);
      canvas.clipPath(contentClipPath);
    }
    super.dispatchDraw(canvas);
    canvas.restoreToCount(saveCount);
    chromeDrawable.drawBorder(canvas);
  }
}
