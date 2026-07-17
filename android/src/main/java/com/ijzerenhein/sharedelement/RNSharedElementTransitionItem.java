package com.ijzerenhein.sharedelement;

// import android.util.Log;
import android.view.View;
import android.view.ViewParent;
import android.view.ViewGroup;
import android.graphics.RectF;

class RNSharedElementTransitionItem {
  // static private final String LOG_TAG = "RNSharedElementTransitionItem";

  private final RNSharedElementNodeManager mNodeManager;
  private final String mName;
  private RNSharedElementNode mNode;
  private boolean mHidden;
  private boolean mNeedsStyle;
  private RNSharedElementStyle mStyle;
  private RNSharedElementNode.Request mStyleRequest;
  private boolean mNeedsContent;
  private RNSharedElementContent mContent;
  private RNSharedElementNode.Request mContentRequest;
  private RectF mClippedLayoutCache;
  private boolean mHasCalledOnMeasure;
  private int mRequestGeneration;
  private long mCaptureDeadlineMs;

  RNSharedElementTransitionItem(RNSharedElementNodeManager nodeManager, String name) {
    mNodeManager = nodeManager;
    mNode = null;
    mName = name;
    mHidden = false;
    mNeedsStyle = false;
    mStyle = null;
    mStyleRequest = null;
    mNeedsContent = false;
    mContent = null;
    mContentRequest = null;
    mClippedLayoutCache = null;
    mHasCalledOnMeasure = false;
    mRequestGeneration = 0;
    mCaptureDeadlineMs = 0L;
  }

  String getName() {
    return mName;
  }

  void setHidden(boolean hidden) {
    if (mHidden == hidden) return;
    mHidden = hidden;
    if (mNode == null) return;
    if (hidden) {
      mNode.addHideRef();
    } else {
      mNode.releaseHideRef();
    }
  }

  boolean getHidden() {
    return mHidden;
  }

  RNSharedElementNode getNode() {
    return mNode;
  }

  void setNode(RNSharedElementNode node) {
    if (mNode == node) {
      if (node != null) mNodeManager.release(node);
      return;
    }
    cancelRequests();
    releaseContent();
    if (mNode != null) {
      if (mHidden) mNode.releaseHideRef();
      mNodeManager.release(mNode);
    }
    // Visibility belongs to one endpoint assignment/session. Carrying it to a
    // replacement hides the new endpoint before its capture is ready.
    mHidden = false;
    mNode = node;
    mNeedsStyle = node != null;
    mStyle = null;
    mNeedsContent = (node != null);
    mContent = null;
    mClippedLayoutCache = null;
    mHasCalledOnMeasure = false;
    mRequestGeneration++;
    mCaptureDeadlineMs = 0L;
  }

  void restartSession() {
    cancelRequests();
    releaseContent();
    setHidden(false);
    mNeedsStyle = mNode != null;
    mStyle = null;
    mNeedsContent = mNode != null;
    mContent = null;
    mClippedLayoutCache = null;
    mHasCalledOnMeasure = false;
    mRequestGeneration++;
    mCaptureDeadlineMs = 0L;
  }

  boolean refreshForRetainedReactivation() {
    if (mNode == null || !mNode.isSourceAttached()) return false;
    restartSession();
    return true;
  }

  boolean getNeedsStyle() {
    return mNeedsStyle;
  }

  void setNeedsStyle(boolean needsStyle) {
    mNeedsStyle = needsStyle;
  }

  void setStyle(RNSharedElementStyle style) {
    mStyleRequest = null;
    mStyle = style;
  }

  RNSharedElementStyle getStyle() {
    return mStyle;
  }

  boolean getNeedsContent() {
    return mNeedsContent;
  }

  void setNeedsContent(boolean needsContent) {
    mNeedsContent = needsContent;
  }

  void setContent(RNSharedElementContent content) {
    mContentRequest = null;
    if (mContent != content) releaseContent();
    mContent = content;
  }

  RNSharedElementContent getContent() {
    return mContent;
  }

  int getRequestGeneration() {
    return mRequestGeneration;
  }

  boolean accepts(RNSharedElementNode node, int generation) {
    return mNode == node && mRequestGeneration == generation;
  }

  void setStyleRequest(RNSharedElementNode.Request request) {
    mStyleRequest = request;
  }

  void setContentRequest(RNSharedElementNode.Request request) {
    mContentRequest = request;
  }

  /**
   * Reconciles a content-policy change without invalidating style or geometry.
   * A newly selected endpoint is armed for capture; an endpoint that became
   * geometry-only cancels its pending pixel request but keeps any immutable
   * descriptor already owned by the session.
   */
  void reconcileContentRequirement(boolean required) {
    if (required) {
      if (mNode != null && mContent == null && mContentRequest == null) {
        mNeedsContent = true;
      }
      return;
    }

    if (mNode != null && mContentRequest != null) {
      mNode.cancelRequest(mContentRequest);
    }
    mContentRequest = null;
    if (mNode != null && mContent == null) mNeedsContent = true;
  }

  void cancelRequests() {
    if (mNode != null) {
      mNode.cancelRequest(mStyleRequest);
      mNode.cancelRequest(mContentRequest);
    }
    mStyleRequest = null;
    mContentRequest = null;
  }

  long ensureCaptureDeadline(long nowMs, long timeoutMs) {
    if (mNode != null && mCaptureDeadlineMs == 0L) {
      mCaptureDeadlineMs = nowMs + timeoutMs;
    }
    return mCaptureDeadlineMs;
  }

  long getCaptureDeadline() {
    return mCaptureDeadlineMs;
  }

  void clearCaptureDeadline() {
    mCaptureDeadlineMs = 0L;
  }

  private void releaseContent() {
    if (mContent != null) mContent.release();
    mContent = null;
  }

  void setHasCalledOnMeasure(boolean hasCalledOnMeasure) {
    mHasCalledOnMeasure = hasCalledOnMeasure;
  }

  boolean getHasCalledOnMeasure() {
    return mHasCalledOnMeasure;
  }

  View getView() {
    return (mNode != null) ? mNode.getResolvedView() : null;
  }

  RectF getClippedLayout() {
    if (mClippedLayoutCache != null) return mClippedLayoutCache;
    if (mStyle == null) return null;

    View ancestorView = mNode != null ? mNode.getAncestorView() : null;
    View view = getView();
    if (view == null) {
      mClippedLayoutCache = new RectF(mStyle.layout);
      return mClippedLayoutCache;
    }

    // Get visible area (some parts may be clipped in a scrollview or something)
    RectF clippedLayout = new RectF(mStyle.layout);
    ViewParent parentView = view.getParent();
    RectF bounds = new RectF();
    while (parentView != null) {
      if (!(parentView instanceof ViewGroup)) break;
      ViewGroup viewGroup = (ViewGroup) parentView;

      // ReactViewGroup applies overflow hidden/scroll in dispatchDraw even when
      // ViewGroup.clipChildren alone does not describe that behavior.
      if (RNSharedElementClipping.clipsTransitionBounds(viewGroup)) {
        RNSharedElementStyle.getLayoutOnScreen(viewGroup, bounds);

        if (!clippedLayout.intersect(bounds)) {
          if (clippedLayout.bottom < bounds.top) {
            clippedLayout.top = bounds.top;
            clippedLayout.bottom = bounds.top;
          }
          if (clippedLayout.top > bounds.bottom) {
            clippedLayout.top = bounds.bottom;
            clippedLayout.bottom = bounds.bottom;
          }
          if (clippedLayout.right < bounds.left) {
            clippedLayout.left = bounds.left;
            clippedLayout.right = bounds.left;
          }
          if (clippedLayout.left > bounds.right) {
            clippedLayout.left = bounds.right;
            clippedLayout.right = bounds.right;
          }
          break;
        }
      }
      if (ancestorView != null && parentView == ancestorView) {
        break;
      }
      parentView = parentView.getParent();
    }

    mClippedLayoutCache = clippedLayout;
    return clippedLayout;
  }
}
