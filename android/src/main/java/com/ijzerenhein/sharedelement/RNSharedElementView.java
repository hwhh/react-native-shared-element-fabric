package com.ijzerenhein.sharedelement;

import android.graphics.RectF;
import android.view.View;

import com.facebook.react.uimanager.ThemedReactContext;

/** Native-owned fixed-host child for one immutable transition layer. */
final class RNSharedElementView extends View {
  private final RNSharedElementDrawable mDrawable;
  private final RectF mContentLayout = new RectF();
  private RNSharedElementDrawable.ViewType mViewType = RNSharedElementDrawable.ViewType.NONE;

  RNSharedElementView(ThemedReactContext context) {
    super(context);
    mDrawable = new RNSharedElementDrawable(context);
    setBackground(mDrawable);
    setLayerType(View.LAYER_TYPE_NONE, null);
  }

  @Override
  public boolean hasOverlappingRendering() {
    return false;
  }

  void reset() {
    mViewType = RNSharedElementDrawable.ViewType.NONE;
    mDrawable.clearContent();
    setAlpha(0.0f);
  }

  void updateContent(
          RectF contentLayout,
          RNSharedElementContent content,
          float alpha) {
    if (content == null) {
      reset();
      return;
    }
    float contentWidth = Math.max(0.0f, contentLayout.width());
    float contentHeight = Math.max(0.0f, contentLayout.height());
    int width = (int) Math.ceil(contentWidth);
    int height = (int) Math.ceil(contentHeight);
    layout(0, 0, width, height);
    setTranslationX(contentLayout.left);
    setTranslationY(contentLayout.top);
    mContentLayout.set(0.0f, 0.0f, contentWidth, contentHeight);
    mViewType = mDrawable.updateContent(content, mContentLayout);
    setAlpha(alpha);
  }
}
