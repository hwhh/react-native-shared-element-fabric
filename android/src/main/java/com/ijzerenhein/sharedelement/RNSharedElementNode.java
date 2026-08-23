package com.ijzerenhein.sharedelement;

import java.util.ArrayList;

import javax.annotation.Nullable;

import android.util.Log;
import android.view.Choreographer;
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
import com.facebook.react.bridge.UiThreadUtil;
import com.facebook.react.bridge.UIManager;
import com.facebook.react.uimanager.IllegalViewOperationException;
import com.facebook.react.uimanager.UIManagerHelper;
import com.facebook.react.uimanager.common.ViewUtil;

import com.facebook.imagepipeline.image.ImageInfo;
import com.facebook.drawee.view.GenericDraweeView;
import com.facebook.drawee.interfaces.DraweeController;
import com.facebook.drawee.controller.BaseControllerListener;
import com.facebook.drawee.backends.pipeline.PipelineDraweeController;

class RNSharedElementNode {
  static private final String LOG_TAG = "RNSharedElementNode";

  static final class Request {
    enum Kind { STYLE, CONTENT }

    final Kind kind;
    final Callback callback;

    Request(Kind kind, Callback callback) {
      this.kind = kind;
      this.callback = callback;
    }
  }

  private final Context mContext;
  @Nullable private final ReactContext mReactContext;
  private final RNSharedElementRegistry mRegistry;
  private final RNSharedElementNodeKey mKey;
  private View mView;
  private View mAncestorView;
  private final boolean mIsParent;
  private ReadableMap mStyleConfig;
  private RNSharedElementStyle mResolveStyle;
  private View mResolvedView;
  private int mRefCount;
  private int mHideRefCount;
  private float mHideAlpha;
  private ArrayList<Request> mStyleRequests;
  private ArrayList<Request> mContentRequests;
  private BaseControllerListener<ImageInfo> mDraweeControllerListener;
  private PipelineDraweeController mListeningDraweeController;
  @Nullable private Choreographer.FrameCallback mRetryFrameCallback;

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
    mStyleRequests = null;
    mContentRequests = null;
    mResolvedView = null;
    mDraweeControllerListener = null;
    mListeningDraweeController = null;
    mRetryFrameCallback = null;
  }

  int getReactTag() {
    return mKey.reactTag;
  }

  RNSharedElementNodeKey getKey() {
    return mKey;
  }

  boolean isSourceAttached() {
    View sourceView = getExactSourceView();
    return sourceView != null && sourceView.isAttachedToWindow();
  }

  int addRef() {
    return ++mRefCount;
  }

  int releaseRef() {
    if (--mRefCount == 0) {
      while (mHideRefCount > 0) releaseHideRef();
      removeDraweeControllerListener();
      cancelRetryFrame();
      mView = null;
      mAncestorView = null;
      mStyleConfig = null;
      mResolvedView = null;
      mContentRequests = null;
      mStyleRequests = null;
    }
    return mRefCount;
  }

  void addHideRef() {
    mHideRefCount++;
    if (mHideRefCount == 1) {
      View sourceView = getExactSourceView();
      if (sourceView == null) return;
      if (sourceView instanceof RNSharedElementHostView) {
        ((RNSharedElementHostView) sourceView).acquireVisibilityLease();
        return;
      }
      mHideAlpha = sourceView.getAlpha();
      sourceView.setAlpha(0);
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
    if (mKey.ancestorGeneration > 0) {
      View exactAncestor = mRegistry.resolve(
              mKey.ancestorSurfaceId,
              mKey.ancestorTag,
              mKey.ancestorGeneration);
      if (exactAncestor == null) {
        mAncestorView = null;
        return null;
      }
      mAncestorView = exactAncestor;
      return exactAncestor;
    }
    if (mAncestorView == null && mKey.ancestorTag > 0) {
      mAncestorView = resolveView(
          mKey.ancestorSurfaceId,
          mKey.ancestorTag,
          mKey.ancestorGeneration);
    }
    return mAncestorView;
  }

  View getResolvedView() {
    View sourceView = getExactSourceView();
    if (sourceView == null) return null;
    if (mResolvedView != null) {
      if (mResolvedView.isAttachedToWindow()
              && (mResolvedView == sourceView || isDescendantOf(mResolvedView, sourceView))) {
        return mResolvedView;
      }
      mResolvedView = null;
    }
    // Fabric mount-race: under the New Architecture the view may not have been
    // mounted when this node was created (mView == null). Re-resolve it from the
    // react tag until it appears; the frame retry drives repeated calls here.
    // Mirrors the iOS nil-retry fix.
    View view = sourceView;
    if (mIsParent) {
      // Null-/type-guard: mView may not be a ViewGroup during a partial mount.
      if (!(sourceView instanceof ViewGroup)) return null;
      int childCount = ((ViewGroup) sourceView).getChildCount();
      if (childCount == 1) {
        view = ((ViewGroup) sourceView).getChildAt(0);
      }
    }
    mResolvedView = RNSharedElementNode.resolveView(view, mResolveStyle);
    return mResolvedView;
  }

  private static boolean isDescendantOf(View child, View ancestor) {
    android.view.ViewParent parent = child.getParent();
    while (parent instanceof View) {
      if (parent == ancestor) return true;
      parent = parent.getParent();
    }
    return false;
  }

  @Nullable
  private View getExactSourceView() {
    if (mKey.mountGeneration > 0) {
      View exactView = mRegistry.resolve(
              mKey.surfaceId,
              mKey.reactTag,
              mKey.mountGeneration);
      if (exactView == null) {
        mResolvedView = null;
        return null;
      }
      if (mView != exactView) {
        mView = exactView;
        mResolvedView = null;
      }
      return exactView;
    }
    if (mView == null) mView = resolveViewFromTag();
    return mView;
  }

  /**
   * Re-resolve the underlying view from its react tag through the Fabric mounting
   * layer. Returns null when the view is not (yet) mounted, which the frame retry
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
  void resolveOnMount(
      @Nullable View view,
      @Nullable View ancestorView,
      @Nullable ReadableMap styleConfig) {
    if (mView == null && view != null) {
      mView = view;
      boolean exactMountedView = mKey.mountGeneration <= 0
              || mRegistry.resolve(mKey.surfaceId, mKey.reactTag, mKey.mountGeneration) == view;
      if (mHideRefCount > 0 && exactMountedView) {
        if (view instanceof RNSharedElementHostView) {
          ((RNSharedElementHostView) view).acquireVisibilityLease();
        } else {
          mHideAlpha = view.getAlpha();
          view.setAlpha(0);
        }
      }
    }
    if (mAncestorView == null && ancestorView != null) mAncestorView = ancestorView;
    if (styleConfig != null) {
      mStyleConfig = styleConfig;
      mResolveStyle = new RNSharedElementStyle(styleConfig, mContext);
    }
  }

  Request requestStyle(Callback callback) {
    Request request = new Request(Request.Kind.STYLE, callback);
    if (mStyleRequests == null) mStyleRequests = new ArrayList<>();
    mStyleRequests.add(request);
    if (!fetchInitialStyle()) {
      scheduleRetryFrame();
    }
    return request;
  }

  private boolean fetchInitialStyle() {
    View view = getResolvedView();
    if (view == null) return false;
    if (mStyleRequests == null || mStyleRequests.isEmpty()) return true;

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
    RNSharedElementStyle.applyNativeStyle(view, style);
    RNSharedElementStyle.getLayoutOnScreen(view, style.layout);
    style.frame = frame;
    RNSharedElementStyle.getLayoutOnScreen(ancestorView, style.ancestorLayout);
    style.ancestorTransform = ancestorTransform;

    // A concurrent transition may capture an endpoint that another transition
    // already leased invisible. Preserve declarative opacity instead of baking
    // that temporary alpha=0 implementation detail into the new clone.
    View sourceView = getExactSourceView();
    if (view instanceof RNSharedElementHostView) {
      style.opacity = ((RNSharedElementHostView) view).getRequestedAlpha();
    } else if (mHideRefCount > 0 && sourceView == view) {
      style.opacity = mHideAlpha;
    } else {
      style.opacity = view.getAlpha();
    }

    // Get elevation
        /*if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.LOLLIPOP) {
            style.elevation = view.getElevation();
        }*/

    //Log.d(LOG_TAG, "Style fetched: " + style);

    // Notify callbacks
    ArrayList<Request> requests = mStyleRequests;
    mStyleRequests = null;
    for (Request request : requests) {
      request.callback.invoke(style, this);
    }
    cancelRetryFrameIfIdle();
    return true;
  }

  Request requestContent(Callback callback) {
    Request request = new Request(Request.Kind.CONTENT, callback);
    if (mContentRequests == null) mContentRequests = new ArrayList<>();
    mContentRequests.add(request);
    if (!fetchInitialContent()) {
      scheduleRetryFrame();
    }
    return request;
  }

  private boolean fetchInitialContent() {
    View view = getResolvedView();
    if (view == null) return false;
    if (mContentRequests == null || mContentRequests.isEmpty()) return true;
    if (!RNSharedElementContent.isReady(view, mKey.captureMode)) {
      // Image has not yet been fetched, listen for it
      addDraweeControllerListener(view);
      return false;
    }

    // Capture one independently-owned immutable bitmap per request/session. Concurrent
    // transitions may share a node identity, but must never share a recyclable capture.
    ArrayList<RNSharedElementContent> captures = new ArrayList<>(mContentRequests.size());
    for (int index = 0; index < mContentRequests.size(); index++) {
      RNSharedElementContent content =
          RNSharedElementContent.capture(
              view,
              mResolveStyle,
              mKey.captureMode,
              mKey.hierarchyCapturePixelBudget);
      if (content == null) {
        for (RNSharedElementContent capture : captures) capture.release();
        return false;
      }
      captures.add(content);
    }

    // Notify callbacks
    ArrayList<Request> requests = mContentRequests;
    mContentRequests = null;
    for (int index = 0; index < requests.size(); index++) {
      requests.get(index).callback.invoke(captures.get(index), this);
    }
    cancelRetryFrameIfIdle();
    return true;
  }

  void cancelRequest(@Nullable Request request) {
    if (request == null) return;
    ArrayList<Request> requests = request.kind == Request.Kind.STYLE
            ? mStyleRequests
            : mContentRequests;
    if (requests != null) requests.remove(request);
    cancelRetryFrameIfIdle();
  }

  private boolean hasPendingRequests() {
    return (mStyleRequests != null && !mStyleRequests.isEmpty())
            || (mContentRequests != null && !mContentRequests.isEmpty());
  }

  private void scheduleRetryFrame() {
    if (!UiThreadUtil.isOnUiThread()) {
      UiThreadUtil.runOnUiThread(this::scheduleRetryFrame);
      return;
    }
    if (mRetryFrameCallback != null || mRefCount <= 0 || !hasPendingRequests()) return;

    Choreographer.FrameCallback callback = new Choreographer.FrameCallback() {
      @Override
      public void doFrame(long frameTimeNanos) {
        // An old frame can still be delivered after cancellation. Identity makes it
        // inert without affecting a newer request scheduled on the same node.
        if (mRetryFrameCallback != this) return;
        mRetryFrameCallback = null;
        if (mRefCount <= 0 || !hasPendingRequests()) return;

        fetchInitialContent();
        fetchInitialStyle();
        if (hasPendingRequests()) scheduleRetryFrame();
      }
    };
    mRetryFrameCallback = callback;
    Choreographer.getInstance().postFrameCallback(callback);
  }

  private void cancelRetryFrameIfIdle() {
    if (hasPendingRequests()) return;
    removeDraweeControllerListener();
    cancelRetryFrame();
  }

  private void cancelRetryFrame() {
    if (!UiThreadUtil.isOnUiThread()) {
      UiThreadUtil.runOnUiThread(this::cancelRetryFrame);
      return;
    }
    Choreographer.FrameCallback callback = mRetryFrameCallback;
    if (callback == null) return;
    mRetryFrameCallback = null;
    Choreographer.getInstance().removeFrameCallback(callback);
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
        removeDraweeControllerListener();
        fetchInitialContent();
      }

      @Override
      public void onFailure(String id, Throwable throwable) {
        Log.d(LOG_TAG, "mDraweeControllerListener.onFailure: " + id + ", throwable: " + throwable);
      }
    };

    mListeningDraweeController = pipelineController;
    pipelineController.addControllerListener(mDraweeControllerListener);
  }

  private void removeDraweeControllerListener() {
    if (mDraweeControllerListener == null) return;
    if (mListeningDraweeController != null) {
      mListeningDraweeController.removeControllerListener(mDraweeControllerListener);
    }
    mDraweeControllerListener = null;
    mListeningDraweeController = null;
  }
}
