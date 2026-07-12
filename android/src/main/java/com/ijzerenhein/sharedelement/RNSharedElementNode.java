package com.ijzerenhein.sharedelement;

import java.util.ArrayList;

import javax.annotation.Nullable;

import android.os.Handler;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Matrix;
import android.graphics.drawable.Animatable;
import android.widget.ImageView;
import android.content.Context;

import com.facebook.react.bridge.Callback;
import com.facebook.react.bridge.ReactContext;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.bridge.UIManager;
import com.facebook.react.uimanager.IllegalViewOperationException;
import com.facebook.react.uimanager.UIManagerHelper;
import com.facebook.react.uimanager.common.ViewUtil;

import com.facebook.imagepipeline.image.ImageInfo;
import com.facebook.drawee.view.GenericDraweeView;
import com.facebook.drawee.interfaces.DraweeController;
import com.facebook.drawee.controller.BaseControllerListener;
import com.facebook.drawee.backends.pipeline.PipelineDraweeController;

abstract class RetryRunnable implements Runnable {
  int numRetries = 0;
}

class RNSharedElementNode {
  static private final String LOG_TAG = "RNSharedElementNode";

  private final Context mContext;
  @Nullable private final ReactContext mReactContext;
  private final RNSharedElementRegistry mRegistry;
  private final RNSharedElementNodeKey mKey;
  private View mView;
  private View mAncestorView;
  private final boolean mIsParent;
  private ReadableMap mStyleConfig;
  private final RNSharedElementStyle mResolveStyle;
  private View mResolvedView;
  private int mRefCount;
  private int mHideRefCount;
  private float mHideAlpha;
  private RNSharedElementStyle mStyleCache;
  private ArrayList<Callback> mStyleCallbacks;
  private RNSharedElementContent mContentCache;
  private ArrayList<Callback> mContentCallbacks;
  private BaseControllerListener<ImageInfo> mDraweeControllerListener;
  private Handler mRetryHandler;

  RNSharedElementNode(
      Context context,
      @Nullable ReactContext reactContext,
      RNSharedElementRegistry registry,
      RNSharedElementNodeKey key,
      View view,
      View ancestorView,
      ReadableMap styleConfig) {
    mReactContext = reactContext;
    mRegistry = registry;
    mKey = key;
    mView = view;
    mAncestorView = ancestorView;
    mIsParent = key.isParent;
    mStyleConfig = styleConfig;
    mResolveStyle = new RNSharedElementStyle(styleConfig, context);
    mContext = context;
    mRefCount = 1;
    mHideRefCount = 0;
    mHideAlpha = 1;
    mStyleCache = null;
    mStyleCallbacks = null;
    mContentCache = null;
    mContentCallbacks = null;
    mResolvedView = null;
    mDraweeControllerListener = null;
    mRetryHandler = null;
  }

  int getReactTag() {
    return mKey.reactTag;
  }

  RNSharedElementNodeKey getKey() {
    return mKey;
  }

  int addRef() {
    return ++mRefCount;
  }

  int releaseRef() {
    if (--mRefCount == 0) {
      while (mHideRefCount > 0) releaseHideRef();
      removeDraweeControllerListener(mResolvedView);
      stopRetryLoop();
      mView = null;
      mAncestorView = null;
      mStyleConfig = null;
      mResolvedView = null;
      mContentCache = null;
      mContentCallbacks = null;
      mStyleCache = null;
      mStyleCallbacks = null;
    }
    return mRefCount;
  }

  void addHideRef() {
    mHideRefCount++;
    if (mHideRefCount == 1) {
      if (mView == null) return;
      if (mView instanceof RNSharedElementHostView) {
        ((RNSharedElementHostView) mView).acquireVisibilityLease();
        return;
      }
      mHideAlpha = mView.getAlpha();
      mView.setAlpha(0);
    }
  }

  void releaseHideRef() {
    if (mHideRefCount == 0) return;
    mHideRefCount--;
    if (mHideRefCount == 0) {
      if (mView instanceof RNSharedElementHostView) {
        ((RNSharedElementHostView) mView).releaseVisibilityLease();
      } else if (mView != null) {
        mView.setAlpha(mHideAlpha);
      }
    }
  }

  private static View resolveView(View view, RNSharedElementStyle style) {
    if (view == null) return null;

    // If the view is a ViewGroup and it contains exactly one
    // imageview with the same size, then use that imageview
    if (view instanceof ViewGroup) {
      ViewGroup viewGroup = (ViewGroup) view;
      if (viewGroup.getChildCount() == 1) {
        View childView = viewGroup.getChildAt(0);
        if (childView instanceof ImageView) {
          int left = childView.getLeft();
          int top = childView.getTop();
          int width = childView.getWidth();
          int height = childView.getHeight();
          int expectedLeft = Math.round(style.borderWidth);
          int expectedTop = Math.round(style.borderWidth);
          int expectedWidth = Math.round((float) viewGroup.getWidth() - (style.borderWidth * 2));
          int expectedHeight = Math.round((float) viewGroup.getHeight() - (style.borderWidth * 2));
          if (((left >= expectedLeft - 1) && (left <= expectedLeft + 1)) &&
                  ((top >= expectedTop - 1) && (top <= expectedTop + 1)) &&
                  ((width >= expectedWidth - 1) && (width <= expectedWidth + 1)) &&
                  ((height >= expectedHeight - 1) && (height <= expectedHeight + 1))) {
            return childView;
          }
        }
      }
    }
    return view;
  }

  View getAncestorView() {
    if (mAncestorView == null && mKey.ancestorTag > 0) {
      mAncestorView = resolveView(
          mKey.ancestorSurfaceId,
          mKey.ancestorTag,
          mKey.ancestorGeneration);
    }
    return mAncestorView;
  }

  View getResolvedView() {
    if (mResolvedView != null) return mResolvedView;
    // Fabric mount-race: under the New Architecture the view may not have been
    // mounted when this node was created (mView == null). Re-resolve it from the
    // react tag until it appears; the retry loop drives repeated calls here.
    // Mirrors the iOS nil-retry fix.
    if (mView == null) {
      mView = resolveViewFromTag();
      if (mView == null) return null;
    }
    View view = mView;
    if (mIsParent) {
      // Null-/type-guard: mView may not be a ViewGroup during a partial mount.
      if (!(mView instanceof ViewGroup)) return null;
      int childCount = ((ViewGroup) mView).getChildCount();
      if (childCount == 1) {
        view = ((ViewGroup) mView).getChildAt(0);
      } else if (childCount <= 0) {
        Log.d(LOG_TAG, "Child for parent doesn't exist");
        return null;
      }
    }
    mResolvedView = RNSharedElementNode.resolveView(view, mResolveStyle);
    return mResolvedView;
  }

  /**
   * Re-resolve the underlying view from its react tag through the Fabric mounting
   * layer. Returns null when the view is not (yet) mounted, which the retry loop
   * tolerates and recovers from.
   */
  @Nullable
  private View resolveViewFromTag() {
    return resolveView(mKey.surfaceId, mKey.reactTag, mKey.mountGeneration);
  }

  @Nullable
  private View resolveView(int surfaceId, int reactTag, int mountGeneration) {
    if (reactTag <= 0) return null;
    if (mountGeneration > 0) {
      return mRegistry.resolve(surfaceId, reactTag, mountGeneration);
    }
    if (mReactContext == null) return null;
    try {
      UIManager uiManager = UIManagerHelper.getUIManager(mReactContext, ViewUtil.getUIManagerType(reactTag));
      if (uiManager == null) return null;
      return uiManager.resolveView(reactTag);
    } catch (IllegalViewOperationException e) {
      return null;
    } catch (Exception e) {
      return null;
    }
  }

  /**
   * Heal a de-duplicated node that was first acquired before its view/ancestor
   * were mounted. A later prop application supplies the now-mounted views, so
   * fill in any slot that is still null without disturbing already-resolved ones.
   */
  void resolveOnMount(@Nullable View view, @Nullable View ancestorView) {
    if (mView == null && view != null) {
      mView = view;
      if (mHideRefCount > 0) {
        if (view instanceof RNSharedElementHostView) {
          ((RNSharedElementHostView) view).acquireVisibilityLease();
        } else {
          mHideAlpha = view.getAlpha();
          view.setAlpha(0);
        }
      }
    }
    if (mAncestorView == null && ancestorView != null) mAncestorView = ancestorView;
  }

  void requestStyle(Callback callback) {
    if (mStyleCache != null) {
      callback.invoke(mStyleCache, this);
      return;
    }
    if (mStyleCallbacks == null) mStyleCallbacks = new ArrayList<>();
    mStyleCallbacks.add(callback);
    if (!fetchInitialStyle()) {
      startRetryLoop();
    }
  }

  private boolean fetchInitialStyle() {
    View view = getResolvedView();
    if (view == null) return false;
    if (mStyleCallbacks == null) return true;

    // Get relative size and position within parent
    int left = view.getLeft();
    int top = view.getTop();
    int width = view.getWidth();
    int height = view.getHeight();
    if (width == 0 && height == 0) return false;
    Matrix transform = RNSharedElementStyle.getAbsoluteViewTransform(view);
    View ancestorView = getAncestorView();
    if (ancestorView == null) {
      if (mKey.ancestorTag > 0) return false;
      ancestorView = view.getRootView();
      if (ancestorView == null) ancestorView = view;
    }
    Matrix ancestorTransform = RNSharedElementStyle.getAbsoluteViewTransform(ancestorView);
    if ((transform == null) || (ancestorTransform == null)) return false;
    Rect frame = new Rect(left, top, left + width, top + height);

    // Create style
    RNSharedElementStyle style = new RNSharedElementStyle(mStyleConfig, mContext);
    RNSharedElementStyle.getLayoutOnScreen(view, style.layout);
    style.frame = frame;
    RNSharedElementStyle.getLayoutOnScreen(ancestorView, style.ancestorLayout);
    style.ancestorTransform = ancestorTransform;

    // Get opacity
    style.opacity = view.getAlpha();

    // Get elevation
        /*if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.LOLLIPOP) {
            style.elevation = view.getElevation();
        }*/

    // Update initial style cache
    mStyleCache = style;

    //Log.d(LOG_TAG, "Style fetched: " + style);

    // Notify callbacks
    ArrayList<Callback> callbacks = mStyleCallbacks;
    mStyleCallbacks = null;
    for (Callback callback : callbacks) {
      callback.invoke(style, this);
    }
    return true;
  }

  void requestContent(Callback callback) {
    if (mContentCache != null) {
      callback.invoke(mContentCache, this);
      return;
    }
    if (mContentCallbacks == null) mContentCallbacks = new ArrayList<>();
    mContentCallbacks.add(callback);
    if (!fetchInitialContent()) {
      startRetryLoop();
    }
  }

  private boolean fetchInitialContent() {
    View view = getResolvedView();
    if (view == null) return false;
    if (mContentCallbacks == null) return true;

    // Verify view size
    int width = view.getWidth();
    int height = view.getHeight();
    if (width == 0 && height == 0) return false;

    // Get content size (e.g. the size of the underlying image of an image-view)
    RectF contentSize = RNSharedElementContent.getSize(view);
    if (contentSize == null) {
      // Image has not yet been fetched, listen for it
      addDraweeControllerListener(view);
      return false;
    }

    // Create content
    RNSharedElementContent content = new RNSharedElementContent();
    content.view = view;
    content.size = contentSize;

    // Update cache
    mContentCache = content;

    // Log.d(LOG_TAG, "Content fetched: " + content);

    // Notify callbacks
    ArrayList<Callback> callbacks = mContentCallbacks;
    mContentCallbacks = null;
    for (Callback callback : callbacks) {
      callback.invoke(content, this);
    }
    return true;
  }

  private void startRetryLoop() {
    if (mRetryHandler != null) return;

    //Log.d(LOG_TAG, "Starting retry loop...");

    mRetryHandler = new Handler();
    // final long startTime = System.nanoTime();
    mRetryHandler.postDelayed(new RetryRunnable() {

      @Override
      public void run() {
        if (mRetryHandler == null) return;
        final RetryRunnable runnable = this;

        runnable.numRetries++;
        //Log.d(LOG_TAG, "Retry loop #" + runnable.numRetries + " ...");
        boolean isContentFetched = fetchInitialContent();
        boolean isStyleFetched = fetchInitialStyle();
        if (!isContentFetched || !isStyleFetched) {
          mRetryHandler.postDelayed(runnable, 8);
        } else {
          //Log.d(LOG_TAG, "Style/content fetch completed after #" + runnable.numRetries + " ...");
          mRetryHandler = null;
        }
      }
    }, 4);
  }

  private void stopRetryLoop() {
    if (mRetryHandler != null) {
      //Log.d(LOG_TAG, "Stopping retry loop...");
      mRetryHandler = null;
    }
  }

  private void addDraweeControllerListener(final View view) {
    if (mDraweeControllerListener != null) return;

    if (!(view instanceof GenericDraweeView)) return;
    GenericDraweeView imageView = (GenericDraweeView) view;
    DraweeController controller = imageView.getController();
    if (!(controller instanceof PipelineDraweeController)) return;
    PipelineDraweeController pipelineController = (PipelineDraweeController) controller;

    mDraweeControllerListener = new BaseControllerListener<ImageInfo>() {
      @Override
      public void onSubmit(String id, Object callerContext) {
        //Log.d(LOG_TAG, "mDraweeControllerListener.onSubmit: " + id + ", callerContext: " + callerContext);
      }

      @Override
      public void onFinalImageSet(
              String id,
              @Nullable final ImageInfo imageInfo,
              @Nullable Animatable animatable) {
        //Log.d(LOG_TAG, "mDraweeControllerListener.onFinalImageSet: " + id + ", imageInfo: " + imageInfo);
        removeDraweeControllerListener(view);
        fetchInitialContent();
      }

      @Override
      public void onFailure(String id, Throwable throwable) {
        Log.d(LOG_TAG, "mDraweeControllerListener.onFailure: " + id + ", throwable: " + throwable);
      }
    };

    pipelineController.addControllerListener(mDraweeControllerListener);
  }

  private void removeDraweeControllerListener(final View view) {
    if (mDraweeControllerListener == null) return;
    GenericDraweeView imageView = (GenericDraweeView) view;
    DraweeController controller = imageView.getController();
    if (!(controller instanceof PipelineDraweeController)) return;
    PipelineDraweeController pipelineController = (PipelineDraweeController) controller;
    pipelineController.removeControllerListener(mDraweeControllerListener);
    mDraweeControllerListener = null;
  }
}
