package com.ijzerenhein.sharedelement;

import java.util.ArrayDeque;
import java.util.ArrayList;

import android.annotation.SuppressLint;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.graphics.Canvas;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Matrix;
import android.view.View;
import android.view.ViewGroup;

import com.facebook.react.bridge.Arguments;
import com.facebook.react.bridge.ReactContext;
import com.facebook.react.bridge.WritableMap;
import com.facebook.react.uimanager.PixelUtil;
import com.facebook.react.uimanager.ThemedReactContext;
import com.facebook.react.uimanager.UIManagerHelper;
import com.facebook.react.uimanager.events.EventDispatcher;

public class RNSharedElementTransition extends ViewGroup {
  private static final long CAPTURE_TIMEOUT_MS = 1_250L;

  enum Item {
    START(0),
    END(1);

    private final int value;

    Item(final int newValue) {
      value = newValue;
    }

    public int getValue() {
      return value;
    }
  }

  private final RNSharedElementNodeManager mNodeManager;
  private RNSharedElementAnimation mAnimation = RNSharedElementAnimation.MOVE;
  private RNSharedElementMoveContent mMoveContent = RNSharedElementMoveContent.START;
  private RNSharedElementAnimation mPendingAnimation = RNSharedElementAnimation.MOVE;
  private boolean mHasPendingAnimation = false;
  private RNSharedElementMoveContent mPendingMoveContent = RNSharedElementMoveContent.START;
  private boolean mHasPendingMoveContent = false;
  private RNSharedElementResize mResize = RNSharedElementResize.AUTO;
  private RNSharedElementAlign mAlign = RNSharedElementAlign.AUTO;
  private float mNodePosition = 0.0f;
  private int mTransitionId = 0;
  private boolean mActive = false;
  private boolean mRetainCapture = false;
  private boolean mRefreshRetainedEnd = false;
  private boolean mConcealStart = true;
  private boolean mConcealEnd = true;
  private boolean mSessionCommitted = false;
  private int mPendingTransitionId = 0;
  private boolean mHasPendingTransitionId = false;
  private boolean mPendingActive = false;
  private boolean mHasPendingActive = false;
  private boolean mPendingRetainCapture = false;
  private boolean mHasPendingRetainCapture = false;
  private boolean mPendingRefreshRetainedEnd = false;
  private boolean mHasPendingRefreshRetainedEnd = false;
  private boolean mPendingConcealStart = true;
  private boolean mHasPendingConcealStart = false;
  private boolean mPendingConcealEnd = true;
  private boolean mHasPendingConcealEnd = false;
  private boolean mStartReadyEmitted = false;
  private boolean mEndReadyEmitted = false;
  private boolean mReadyEmitted = false;
  private boolean mRestoredEmitted = true;
  private boolean mCaptureFailureLatched = false;
  private boolean mCaptureRetained = false;
  private boolean mRefreshingRetainedCapture = false;
  private int mFailedTransitionId = 0;
  private boolean mReactLayoutSet = false;
  private boolean mInitialLayoutPassCompleted = false;
  private boolean mInitialNodePositionSet = false;
  private final ArrayList<RNSharedElementTransitionItem> mItems = new ArrayList<>();
  private final RNSharedElementNode[] mPendingNodes = new RNSharedElementNode[2];
  private final boolean[] mHasPendingNode = new boolean[2];
  private final Handler mMainHandler = new Handler(Looper.getMainLooper());
  private final Runnable mCaptureTimeoutRunnable = this::checkCaptureDeadlines;
  // All view-manager commits, capture completions, and lifecycle draining are
  // confined to the main looper. One immutable FIFO keeps events out of Fabric
  // mount transactions without allowing a newer session to overtake restore.
  private final ArrayDeque<LifecycleSnapshot> mPendingLifecycle = new ArrayDeque<>();
  private final Runnable mLifecycleDrainRunnable = this::drainLifecycle;
  private boolean mLifecycleDrainScheduled = false;
  private final int[] mParentOffset = new int[2];
  // Reusable scratch rects, mutated and fully consumed within a single updateLayout
  // pass, to avoid per-frame heap allocations during the (per-frame) animation.
  private final RectF mStartClipInsets = new RectF();
  private final RectF mEndClipInsets = new RectF();
  private final RectF mInterpolatedClipInsets = new RectF();
  private final RectF mParentLayout = new RectF();
  private final RectF mHostLayout = new RectF();
  private final RectF mStartLayout = new RectF();
  private final RectF mEndLayout = new RectF();
  private final RectF mStartClippedLayout = new RectF();
  private final RectF mEndClippedLayout = new RectF();
  private final RectF mInterpolatedLayout = new RectF();
  private final RectF mStartContentLayout = new RectF();
  private final RectF mEndContentLayout = new RectF();
  private final RectF mMeasuredContentLayout = new RectF();
  private final Matrix mNormalizationTransform = new Matrix();
  private final RNSharedElementStyle mInterpolatedStyle = new RNSharedElementStyle();
  private final RNSharedElementFrameState mFrameState = new RNSharedElementFrameState();
  private final RNSharedElementFrameState.Rect mGeometryStartLayout =
          new RNSharedElementFrameState.Rect();
  private final RNSharedElementFrameState.Rect mGeometryEndLayout =
          new RNSharedElementFrameState.Rect();
  private final RNSharedElementFrameState.Rect mMeasuredContainer =
          new RNSharedElementFrameState.Rect();
  private final RNSharedElementFrameState.Rect mMeasuredContent =
          new RNSharedElementFrameState.Rect();
  private final RNSharedElementGeometry.ContentSpec mStartContentSpec =
          new RNSharedElementGeometry.ContentSpec();
  private final RNSharedElementGeometry.ContentSpec mEndContentSpec =
          new RNSharedElementGeometry.ContentSpec();
  private final RNSharedElementGeometry.ContentSpec mMeasuredContentSpec =
          new RNSharedElementGeometry.ContentSpec();
  private final Rect mClipBounds = new Rect();
  private boolean mRequiresClipping = false;
  private final Rect mAppliedClipBounds = new Rect();
  private boolean mAppliedRequiresClipping = false;
  private final RNSharedElementSurfaceView mSurfaceView;
  private int mInitialVisibleAncestorIndex = -1;

  public RNSharedElementTransition(ThemedReactContext context, RNSharedElementNodeManager nodeManager) {
    super(context);
    mNodeManager = nodeManager;
    setClipChildren(false);
    setClipToPadding(false);
    setVisibility(INVISIBLE);
    mItems.add(new RNSharedElementTransitionItem(nodeManager, "start"));
    mItems.add(new RNSharedElementTransitionItem(nodeManager, "end"));

    mSurfaceView = new RNSharedElementSurfaceView(context);
    addView(mSurfaceView);
  }

  void releaseData() {
    cancelPendingLifecycle();
    restoreEndpoints(false);
    for (int index = 0; index < mPendingNodes.length; index++) {
      if (mHasPendingNode[index] && mPendingNodes[index] != null) {
        mNodeManager.release(mPendingNodes[index]);
      }
      mPendingNodes[index] = null;
      mHasPendingNode[index] = false;
    }
    for (RNSharedElementTransitionItem item : mItems) {
      item.setNode(null);
    }
  }

  RNSharedElementNodeManager getNodeManager() {
    return mNodeManager;
  }

  void setItemNode(Item item, RNSharedElementNode node) {
    mSurfaceView.reset();
    mItems.get(item.getValue()).setNode(node);
    resetReadiness();
    reconcileContentRequirements();
    requestStylesAndContent(false);
  }

  void setPendingItemNode(Item item, RNSharedElementNode node) {
    int index = item.getValue();
    if (mHasPendingNode[index] && mPendingNodes[index] != null) {
      mNodeManager.release(mPendingNodes[index]);
    }
    mPendingNodes[index] = node;
    mHasPendingNode[index] = true;
  }

  void setPendingTransitionId(final int transitionId) {
    mPendingTransitionId = transitionId;
    mHasPendingTransitionId = true;
  }

  void setPendingActive(final boolean active) {
    mPendingActive = active;
    mHasPendingActive = true;
  }

  void setPendingRetainCapture(final boolean retainCapture) {
    mPendingRetainCapture = retainCapture;
    mHasPendingRetainCapture = true;
  }

  void setPendingRefreshRetainedEnd(final boolean refreshRetainedEnd) {
    mPendingRefreshRetainedEnd = refreshRetainedEnd;
    mHasPendingRefreshRetainedEnd = true;
  }

  void setPendingConcealStart(final boolean concealStart) {
    mPendingConcealStart = concealStart;
    mHasPendingConcealStart = true;
  }

  void setPendingConcealEnd(final boolean concealEnd) {
    mPendingConcealEnd = concealEnd;
    mHasPendingConcealEnd = true;
  }

  void setPendingAnimation(final RNSharedElementAnimation animation) {
    mPendingAnimation = animation;
    mHasPendingAnimation = true;
  }

  void setPendingMoveContent(final RNSharedElementMoveContent moveContent) {
    mPendingMoveContent = moveContent;
    mHasPendingMoveContent = true;
  }

  /**
   * Fabric does not guarantee the order in which generated prop setters run.
   * Commit session identity, activity, retention, and both endpoint slots
   * together after the complete prop transaction so no intermediate session
   * can hide content or emit lifecycle events.
   */
  void commitPendingProps() {
    int nextTransitionId = mHasPendingTransitionId
            ? mPendingTransitionId
            : mTransitionId;
    boolean requestedActive = mHasPendingActive ? mPendingActive : mActive;
    boolean nextRetainCapture = mHasPendingRetainCapture
            ? mPendingRetainCapture
            : mRetainCapture;
    boolean nextRefreshRetainedEnd = mHasPendingRefreshRetainedEnd
            ? mPendingRefreshRetainedEnd
            : mRefreshRetainedEnd;
    boolean nextConcealStart = mHasPendingConcealStart
            ? mPendingConcealStart
            : mConcealStart;
    boolean nextConcealEnd = mHasPendingConcealEnd
            ? mPendingConcealEnd
            : mConcealEnd;
    RNSharedElementAnimation nextAnimation = mHasPendingAnimation
            ? mPendingAnimation
            : mAnimation;
    RNSharedElementMoveContent nextMoveContent = mHasPendingMoveContent
            ? mPendingMoveContent
            : mMoveContent;
    if (mCaptureFailureLatched && nextTransitionId != mFailedTransitionId) {
      mCaptureFailureLatched = false;
    }
    boolean nextActive = requestedActive
            && !(mCaptureFailureLatched && nextTransitionId == mFailedTransitionId);
    boolean firstCommit = !mSessionCommitted;
    boolean wasActive = mActive;
    boolean wasCaptureRetained = mCaptureRetained;
    boolean wasRefreshingRetainedCapture = mRefreshingRetainedCapture;
    boolean transitionChanged = mSessionCommitted
            && nextTransitionId != mTransitionId;
    boolean activityChanged = mSessionCommitted && nextActive != mActive;
    boolean visibilityPolicyChanged = mSessionCommitted
            && (nextConcealStart != mConcealStart
                || nextConcealEnd != mConcealEnd);
    boolean contentPolicyChanged = mSessionCommitted
            && (nextAnimation != mAnimation || nextMoveContent != mMoveContent);

    if (mSessionCommitted && wasActive && (transitionChanged || !nextActive)) {
      // Restore and acknowledge the old session before adopting the new ID.
      restoreEndpoints(true);
    }
    if (transitionChanged) discardCapturedSession();

    mTransitionId = nextTransitionId;
    mActive = nextActive;
    mRetainCapture = nextRetainCapture;
    mRefreshRetainedEnd = nextRefreshRetainedEnd;
    mConcealStart = nextConcealStart;
    mConcealEnd = nextConcealEnd;
    mAnimation = nextAnimation;
    mMoveContent = nextMoveContent;
    mSessionCommitted = true;
    mHasPendingTransitionId = false;
    mHasPendingActive = false;
    mHasPendingRetainCapture = false;
    mHasPendingRefreshRetainedEnd = false;
    mHasPendingConcealStart = false;
    mHasPendingConcealEnd = false;
    mHasPendingAnimation = false;
    mHasPendingMoveContent = false;

    boolean nodesChanged = false;
    for (int index = 0; index < mPendingNodes.length; index++) {
      if (mHasPendingNode[index]) {
        nodesChanged |= mItems.get(index).getNode() != mPendingNodes[index];
      }
    }
    for (int index = 0; index < mPendingNodes.length; index++) {
      if (!mHasPendingNode[index]) continue;
      RNSharedElementTransitionItem item = mItems.get(index);
      RNSharedElementNode node = mPendingNodes[index];
      item.setNode(node);
      mPendingNodes[index] = null;
      mHasPendingNode[index] = false;
    }
    if (nodesChanged || contentPolicyChanged) reconcileContentRequirements();

    boolean retainedIdentityChanged = nodesChanged
            && (wasCaptureRetained || wasRefreshingRetainedCapture);
    if (retainedIdentityChanged) discardCapturedSession();

    boolean resumeRetainedCapture = !firstCommit
            && !wasActive
            && mActive
            && !transitionChanged
            && !nodesChanged
            && mRetainCapture
            && wasCaptureRetained;

    if (firstCommit || transitionChanged || activityChanged || nodesChanged
            || contentPolicyChanged) {
      mInitialVisibleAncestorIndex = -1;
      resetReadiness();
    }

    if (!mActive) {
      // Inactive is a stable restored state, including the initial mount.
      for (RNSharedElementTransitionItem item : mItems) item.setHidden(false);
      cancelCaptureTracking();
      hideRenderer();
      boolean canRetain = activityChanged
              && wasActive
              && !transitionChanged
              && !nodesChanged
              && mRetainCapture
              && !mCaptureFailureLatched
              && isSessionReady();
      if (canRetain) {
        mCaptureRetained = true;
        mRefreshingRetainedCapture = false;
      } else if (!mRetainCapture
              || transitionChanged
              || nodesChanged
              || (activityChanged && wasActive)
              || !mCaptureRetained) {
        discardCapturedSession();
      }
      mRestoredEmitted = true;
      return;
    }

    if (resumeRetainedCapture) {
      prepareRetainedReactivation();
    } else if (firstCommit || transitionChanged || activityChanged) {
      discardCapturedSession();
    }

    boolean sessionChanged = firstCommit || transitionChanged || activityChanged;
    if (sessionChanged) mRestoredEmitted = false;
    if (!sessionChanged && !nodesChanged && !contentPolicyChanged) {
      if (visibilityPolicyChanged) updateNodeVisibility();
      return;
    }
    showRenderer();
    requestStylesAndContent(false);
    updateCaptureDeadlines();
    updateLayout();
    updateNodeVisibility();
    updateLifecycle();
  }

  private boolean endpointRequiresContent(int itemIndex) {
    boolean startConfigured = mItems.get(Item.START.getValue()).getNode() != null;
    boolean endConfigured = mItems.get(Item.END.getValue()).getNode() != null;
    boolean endpointIsEnd = itemIndex == Item.END.getValue();
    if (mAnimation != RNSharedElementAnimation.MOVE) {
      return endpointIsEnd ? endConfigured : startConfigured;
    }

    boolean moveUsesEnd =
            (mMoveContent == RNSharedElementMoveContent.END && endConfigured)
            || (!startConfigured && endConfigured);
    return endpointIsEnd ? moveUsesEnd : (startConfigured && !moveUsesEnd);
  }

  private void reconcileContentRequirements() {
    for (int itemIndex = 0; itemIndex < mItems.size(); itemIndex++) {
      mItems.get(itemIndex).reconcileContentRequirement(
              endpointRequiresContent(itemIndex));
    }
  }

  void setResize(final RNSharedElementResize resize) {
    if (mResize != resize) {
      mResize = resize;
      updateLayout();
    }
  }

  void setAlign(final RNSharedElementAlign align) {
    if (mAlign != align) {
      mAlign = align;
      updateLayout();
    }
  }

  void setNodePosition(final float nodePosition) {
    float sanitizedPosition = RNSharedElementNativeValues.sanitizeProgress(
        nodePosition,
        mNodePosition);
    boolean firstPosition = !mInitialNodePositionSet;
    mInitialNodePositionSet = true;
    if (mNodePosition != sanitizedPosition || firstPosition) {
      mNodePosition = sanitizedPosition;
      updateLayout();
    }
  }

  @Override
  @SuppressLint("MissingSuperCall")
  public void requestLayout() {
    // No-op, terminate `requestLayout` here, all layout is updated in the
    // `updateLayout` function
  }

  @Override
  protected void onLayout(boolean changed, int left, int top, int right, int bottom) {
    if (!mReactLayoutSet) {
      mReactLayoutSet = true;

      // Wait for the whole layout pass to have completed before
      // requesting the layout and content
      requestStylesAndContent(true);
      mInitialLayoutPassCompleted = true;
      updateCaptureDeadlines();
      updateLayout();
      updateNodeVisibility();
      updateLifecycle();
    }
  }

  @Override
  public boolean hasOverlappingRendering() {
    return false;
  }

  @Override
  protected void dispatchDraw(Canvas canvas) {
    if (mRequiresClipping) {
      canvas.clipRect(mClipBounds);
    }
    super.dispatchDraw(canvas);

    // Draw content
    //Paint backgroundPaint = new Paint();
    //backgroundPaint.setColor(Color.argb(128, 255, 0, 0));
    //canvas.drawRect(0, 0, getWidth(), getHeight(), backgroundPaint);
  }

  private void requestStylesAndContent(boolean force) {
    if (!mActive || (!mInitialLayoutPassCompleted && !force)) return;
    for (int index = 0; index < mItems.size(); index++) {
      final int itemIndex = index;
      final RNSharedElementTransitionItem item = mItems.get(index);
      if (item.getNeedsStyle()) {
        item.setNeedsStyle(false);
        RNSharedElementNode requestedNode = item.getNode();
        int requestGeneration = item.getRequestGeneration();
        RNSharedElementNode.Request request = requestedNode.requestStyle(args -> {
          if (!item.accepts((RNSharedElementNode) args[1], requestGeneration)) return;
          RNSharedElementStyle style = (RNSharedElementStyle) args[0];
          item.setStyle(style);
          updateCaptureDeadlines();
          updateLayout();
          updateNodeVisibility();
          updateLifecycle();
        });
        if (item.getStyle() == null && item.accepts(requestedNode, requestGeneration)) {
          item.setStyleRequest(request);
        }
      }
      if (item.getNeedsContent() && endpointRequiresContent(itemIndex)) {
        item.setNeedsContent(false);
        RNSharedElementNode requestedNode = item.getNode();
        int requestGeneration = item.getRequestGeneration();
        RNSharedElementNode.Request request = requestedNode.requestContent(args -> {
          RNSharedElementContent content = (RNSharedElementContent) args[0];
          if (!item.accepts((RNSharedElementNode) args[1], requestGeneration)) {
            content.release();
            return;
          }
          if (!endpointRequiresContent(itemIndex)) {
            content.release();
            item.reconcileContentRequirement(false);
            return;
          }
          item.setContent(content);
          updateCaptureDeadlines();
          updateLayout();
          updateNodeVisibility();
          updateLifecycle();
        });
        if (item.getContent() == null && item.accepts(requestedNode, requestGeneration)) {
          item.setContentRequest(request);
        }
      }
    }
    updateCaptureDeadlines();
  }

  private void updateLayout() {
    if (!mInitialLayoutPassCompleted || !mActive) return;

    // Local data
    RNSharedElementTransitionItem startItem = mItems.get(Item.START.getValue());
    RNSharedElementTransitionItem endItem = mItems.get(Item.END.getValue());

    // Get parent offset
    View parent = (View) getParent();
    if (parent == null) return;
    parent.getLocationInWindow(mParentOffset);
    mHostLayout.set(
            mParentOffset[0],
            mParentOffset[1],
            mParentOffset[0] + getWidth(),
            mParentOffset[1] + getHeight());

    // Get styles
    RNSharedElementStyle startStyle = startItem.getStyle();
    RNSharedElementStyle endStyle = endItem.getStyle();
    if ((startStyle == null) && (endStyle == null)) return;

    // Get content
    RNSharedElementContent startContent = startItem.getContent();
    RNSharedElementContent endContent = endItem.getContent();
    // MOVE defaults to semantic START identity. Reverse coordinators can
    // explicitly select refreshed END pixels without changing START -> END
    // geometry. A one-sided transition still falls back to its sole content.
    boolean moveUsesEndContent = moveUsesEndContent();

    // Determine starting scene that is currently visible to the user
    if (mInitialVisibleAncestorIndex < 0) {
      if ((startStyle != null) && (endStyle == null)) {
        mInitialVisibleAncestorIndex = (endItem.getNode() == null) ? 1 : 0;
      } else if ((endStyle != null) && (startStyle == null)) {
        mInitialVisibleAncestorIndex = (startItem.getNode() == null) ? 0 : 1;
      } else if ((startStyle != null) && (endStyle != null)) {
        float startAncestorVisibility = RNSharedElementStyle.getAncestorVisibility(parent, startStyle);
        float endAncestorVisibility = RNSharedElementStyle.getAncestorVisibility(parent, endStyle);
        mInitialVisibleAncestorIndex = endAncestorVisibility > startAncestorVisibility ? 1 : 0;
      } else {
        // Wait for both styles before deciding which ancestor is currently visible to the user
      }
    }

    // Normalize endpoint layouts into transition-owned storage. This avoids allocating RectF and
    // Matrix instances as progress updates arrive on the UI thread.
    boolean startCompensate = mInitialVisibleAncestorIndex == 1;
    boolean endCompensate = mInitialVisibleAncestorIndex == 0;
    RNSharedElementStyle.normalizeLayoutInto(
            mStartLayout,
            startCompensate,
            startStyle != null ? startStyle.layout : null,
            startStyle,
            mParentOffset,
            mNormalizationTransform);
    RNSharedElementStyle.normalizeLayoutInto(
            mEndLayout,
            endCompensate,
            endStyle != null ? endStyle.layout : null,
            endStyle,
            mParentOffset,
            mNormalizationTransform);

    // Get clipped areas
    RNSharedElementStyle.normalizeLayoutInto(
            mStartClippedLayout,
            startCompensate,
            startStyle != null ? startItem.getClippedLayout() : null,
            startStyle,
            mParentOffset,
            mNormalizationTransform);
    RNSharedElementStyle.normalizeLayoutInto(
            mEndClippedLayout,
            endCompensate,
            endStyle != null ? endItem.getClippedLayout() : null,
            endStyle,
            mParentOffset,
            mNormalizationTransform);
    RectF startClipInsets = getClipInsets(mStartClipInsets, mStartLayout, mStartClippedLayout);
    RectF endClipInsets = getClipInsets(mEndClipInsets, mEndLayout, mEndClippedLayout);

    RectF effectiveStartLayout = startStyle != null ? mStartLayout : mEndLayout;
    RectF effectiveEndLayout = endStyle != null ? mEndLayout : mStartLayout;
    if (startStyle == null && !mInitialNodePositionSet) {
      mNodePosition = 1.0f;
      mInitialNodePositionSet = true;
    }
    copyToGeometry(effectiveStartLayout, mGeometryStartLayout);
    copyToGeometry(effectiveEndLayout, mGeometryEndLayout);
    configureContentSpec(mStartContentSpec, startContent, startStyle, endStyle);
    configureContentSpec(mEndContentSpec, endContent, startStyle, endStyle);
    RNSharedElementGeometry.evaluateInto(
            mFrameState,
            mGeometryStartLayout,
            mGeometryEndLayout,
            mStartContentSpec,
            mEndContentSpec,
            mNodePosition,
            mResize,
            mAlign);
    copyToAndroid(mFrameState.container, mInterpolatedLayout);
    copyToAndroid(mFrameState.startContent, mStartContentLayout);
    copyToAndroid(mFrameState.endContent, mEndContentLayout);

    RectF interpolatedLayout = mInterpolatedLayout;
    RectF interpolatedClipInsets;
    RNSharedElementStyle interpolatedStyle;
    if ((startStyle != null) && (endStyle != null)) {
      interpolatedClipInsets = getInterpolatedClipInsets(
              mInterpolatedClipInsets,
              interpolatedLayout,
              startClipInsets,
              mStartClippedLayout,
              endClipInsets,
              mEndClippedLayout,
              mNodePosition);
      interpolatedStyle = RNSharedElementStyle.getInterpolatedStyleInto(
              mInterpolatedStyle, startStyle, endStyle, mNodePosition);
    } else if (startStyle != null) {
      interpolatedStyle = startStyle;
      interpolatedClipInsets = startClipInsets;
    } else {
      interpolatedStyle = endStyle;
      interpolatedClipInsets = endClipInsets;
    }

    // Calculate outer frame rect. Apply clipping insets if needed
    RectF parentLayout = mParentLayout;
    if (interpolatedClipInsets.left > 0.0f || interpolatedClipInsets.top > 0.0f || interpolatedClipInsets.right > 0.0f || interpolatedClipInsets.bottom > 0.0f) {
      parentLayout.set(interpolatedLayout);
      parentLayout.left += interpolatedClipInsets.left;
      parentLayout.top += interpolatedClipInsets.top;
      parentLayout.right -= interpolatedClipInsets.right;
      parentLayout.bottom -= interpolatedClipInsets.bottom;
      mRequiresClipping = true;
      mClipBounds.set(
              (int) Math.floor(parentLayout.left - mHostLayout.left),
              (int) Math.floor(parentLayout.top - mHostLayout.top),
              (int) Math.ceil(parentLayout.right - mHostLayout.left),
              (int) Math.ceil(parentLayout.bottom - mHostLayout.top));
    } else {
      mRequiresClipping = false;
    }

    // Fabric owns this host's absolute-fill frame. Resizing or translating that
    // managed view from a prop setter corrupts Android's RenderNode damage region
    // and can erase unrelated siblings for a frame. Keep the host fixed and move
    // only the native-owned renderer surface within its local coordinates.

    boolean renderStart = mAnimation != RNSharedElementAnimation.FADE_IN
            && !(mAnimation == RNSharedElementAnimation.MOVE && moveUsesEndContent);
    boolean renderEnd = mAnimation == RNSharedElementAnimation.FADE
            || mAnimation == RNSharedElementAnimation.FADE_IN
            || (mAnimation == RNSharedElementAnimation.MOVE && moveUsesEndContent);
    float startAlpha = RNSharedElementPlaneMath.startContentOpacity(
            mAnimation,
            mResize,
            mNodePosition,
            startContent != null && startContent.opaque,
            endContent != null && endContent.opaque,
            sameRect(mStartContentLayout, mEndContentLayout));
    float endAlpha = mAnimation == RNSharedElementAnimation.MOVE && moveUsesEndContent
            ? 1.0f
            : RNSharedElementPlaneMath.endContentOpacity(mAnimation, mNodePosition);
    float chromeAlpha = RNSharedElementPlaneMath.chromeOpacity(
            mAnimation,
            mNodePosition,
            startContent != null && startContent.metadata.includesChrome,
            endContent != null && endContent.metadata.includesChrome,
            moveUsesEndContent);
    float shadowAlpha = RNSharedElementPlaneMath.shadowOpacity(mAnimation, mNodePosition);

    // A single surface owns shadow/background/border; endpoint children draw pixels only.
    // Surface alpha applies interpolated endpoint opacity once to the complete composition.
    mSurfaceView.update(
            interpolatedLayout,
            mHostLayout,
            mStartContentLayout,
            mEndContentLayout,
            mFrameState.clipsContent,
            interpolatedStyle,
            chromeAlpha,
            shadowAlpha,
            renderStart ? startContent : null,
            renderEnd ? endContent : null,
            startAlpha,
            endAlpha);

    // The surface view invalidates itself (element-sized damage). This host's
    // own display list only embeds the clip rect drawn in dispatchDraw, so a
    // host-level invalidate — which re-rasterizes the entire full-screen
    // hardware layer — is required only when that clip state changes.
    if (mRequiresClipping != mAppliedRequiresClipping
            || (mRequiresClipping && !mClipBounds.equals(mAppliedClipBounds))) {
      mAppliedRequiresClipping = mRequiresClipping;
      mAppliedClipBounds.set(mClipBounds);
      invalidate();
    }

    // Fire events
    if ((startStyle != null) && (startContent != null) && !startItem.getHasCalledOnMeasure()) {
      startItem.setHasCalledOnMeasure(true);
      resolveMeasuredContentLayout(
              mMeasuredContentLayout, mStartLayout, startContent, startStyle);
      fireMeasureEvent(
              "startNode",
              startItem,
              mStartLayout,
              mStartClippedLayout,
              mMeasuredContentLayout);
    }
    if ((endStyle != null) && (endContent != null) && !endItem.getHasCalledOnMeasure()) {
      endItem.setHasCalledOnMeasure(true);
      resolveMeasuredContentLayout(
              mMeasuredContentLayout, mEndLayout, endContent, endStyle);
      fireMeasureEvent(
              "endNode",
              endItem,
              mEndLayout,
              mEndClippedLayout,
              mMeasuredContentLayout);
    }
  }

  private boolean moveUsesEndContent() {
    return mAnimation == RNSharedElementAnimation.MOVE
            && endpointRequiresContent(Item.END.getValue());
  }

  private static void configureContentSpec(
          RNSharedElementGeometry.ContentSpec out,
          RNSharedElementContent content,
          RNSharedElementStyle startStyle,
          RNSharedElementStyle endStyle) {
    boolean intrinsic = content != null && content.metadata.usesIntrinsicGeometry;
    RNSharedElementGeometry.ContentMode startMode = intrinsic && startStyle != null
            ? RNSharedElementContent.getContentMode(startStyle.scaleType)
            : null;
    RNSharedElementGeometry.ContentMode endMode = intrinsic && endStyle != null
            ? RNSharedElementContent.getContentMode(endStyle.scaleType)
            : null;
    if (startMode == null) {
      startMode = endMode != null
              ? endMode
              : RNSharedElementGeometry.ContentMode.STRETCH;
    }
    if (endMode == null) endMode = startMode;
    out.set(
            intrinsic ? content.width : 0.0f,
            intrinsic ? content.height : 0.0f,
            startMode,
            endMode);
  }

  private void resolveMeasuredContentLayout(
          RectF out,
          RectF container,
          RNSharedElementContent content,
          RNSharedElementStyle style) {
    copyToGeometry(container, mMeasuredContainer);
    configureContentSpec(mMeasuredContentSpec, content, style, style);
    RNSharedElementGeometry.layoutContentInto(
            mMeasuredContent,
            mMeasuredContainer,
            mMeasuredContentSpec,
            mMeasuredContentSpec.startMode);
    copyToAndroid(mMeasuredContent, out);
  }

  private static void copyToGeometry(
          RectF source,
          RNSharedElementFrameState.Rect destination) {
    destination.set(source.left, source.top, source.right, source.bottom);
  }

  private static void copyToAndroid(
          RNSharedElementFrameState.Rect source,
          RectF destination) {
    destination.set(source.left, source.top, source.right, source.bottom);
  }

  private static boolean sameRect(RectF first, RectF second) {
    final float epsilon = 0.5f;
    return Math.abs(first.left - second.left) <= epsilon
            && Math.abs(first.top - second.top) <= epsilon
            && Math.abs(first.right - second.right) <= epsilon
            && Math.abs(first.bottom - second.bottom) <= epsilon;
  }

  private void updateNodeVisibility() {
    RNSharedElementTransitionItem startItem = mItems.get(Item.START.getValue());
    RNSharedElementTransitionItem endItem = mItems.get(Item.END.getValue());
    boolean startReady = isItemReady(startItem);
    boolean endReady = isItemReady(endItem);
    // START owns continuity. Once its immutable clone is ready it stays visible and leased while
    // a late END capture resolves; END alone can own the renderer only for a missing START route.
    boolean rendererReady = mRefreshingRetainedCapture
            ? isSessionReady()
            : startReady || (startItem.getNode() == null && endReady);
    // MOVE never substitutes the opposite endpoint while its selected content
    // owner is pending. One-sided fallback uses the same total policy.
    boolean selectedContentReady = mAnimation != RNSharedElementAnimation.MOVE
            || (endpointRequiresContent(Item.START.getValue())
                ? startReady
                : (endpointRequiresContent(Item.END.getValue()) && endReady));
    rendererReady = rendererReady && selectedContentReady;
    mSurfaceView.setRendererVisible(mActive && rendererReady);

    for (RNSharedElementTransitionItem item : mItems) {
      boolean hidden = mActive && rendererReady && isItemReady(item);
      if (item == startItem && !mConcealStart) hidden = false;
      if (item == endItem && !mConcealEnd) hidden = false;
      if (hidden && (mAnimation == RNSharedElementAnimation.FADE_IN) && item.getName().equals("start"))
        hidden = false;
      if (hidden && (mAnimation == RNSharedElementAnimation.FADE_OUT) && item.getName().equals("end"))
        hidden = false;
      item.setHidden(hidden);
    }
  }

  private boolean isItemReady(RNSharedElementTransitionItem item) {
    int itemIndex = item == mItems.get(Item.START.getValue())
            ? Item.START.getValue()
            : Item.END.getValue();
    return item.getNode() != null
            && item.getStyle() != null
            && (!endpointRequiresContent(itemIndex) || item.getContent() != null);
  }

  private boolean isSessionReady() {
    RNSharedElementTransitionItem startItem = mItems.get(Item.START.getValue());
    RNSharedElementTransitionItem endItem = mItems.get(Item.END.getValue());
    boolean startPresent = startItem.getNode() != null;
    boolean endPresent = endItem.getNode() != null;
    return (startPresent || endPresent)
            && (!startPresent || isItemReady(startItem))
            && (!endPresent || isItemReady(endItem));
  }

  private void discardCapturedSession() {
    mCaptureRetained = false;
    mRefreshingRetainedCapture = false;
    for (RNSharedElementTransitionItem item : mItems) item.restartSession();
    mSurfaceView.reset();
  }

  private void prepareRetainedReactivation() {
    mCaptureRetained = false;
    mRefreshingRetainedCapture = true;
    // START is the pinned visual origin even when native-stack keeps its host
    // attached. END refresh is explicit; a detached END keeps its descriptor.
    if (mRefreshRetainedEnd) {
      mItems.get(Item.END.getValue()).refreshForRetainedReactivation();
    }
    mSurfaceView.reset();
  }

  private void updateCaptureDeadlines() {
    mMainHandler.removeCallbacks(mCaptureTimeoutRunnable);
    if (!mActive || !mInitialLayoutPassCompleted || mCaptureFailureLatched) return;

    long nowMs = SystemClock.uptimeMillis();
    long earliestDeadlineMs = Long.MAX_VALUE;
    for (RNSharedElementTransitionItem item : mItems) {
      // An absent endpoint is a valid open-session state. Its deadline begins only when a
      // concrete node is assigned, so waiting for navigation to mount END cannot fail START.
      if (item.getNode() == null || isItemReady(item)) {
        item.clearCaptureDeadline();
        continue;
      }
      long deadlineMs = item.ensureCaptureDeadline(nowMs, CAPTURE_TIMEOUT_MS);
      if (deadlineMs <= nowMs) {
        failCapture(item.getName() + "-capture-timeout");
        return;
      }
      earliestDeadlineMs = Math.min(earliestDeadlineMs, deadlineMs);
    }

    if (earliestDeadlineMs != Long.MAX_VALUE) {
      mMainHandler.postDelayed(
              mCaptureTimeoutRunnable,
              Math.max(1L, earliestDeadlineMs - nowMs));
    }
  }

  private void checkCaptureDeadlines() {
    updateCaptureDeadlines();
  }

  private void failCapture(String reason) {
    if (mCaptureFailureLatched && mFailedTransitionId == mTransitionId) return;
    mCaptureFailureLatched = true;
    mFailedTransitionId = mTransitionId;
    queueLifecycle("capture-failed", reason);
    mActive = false;
    restoreEndpoints(true);
    discardCapturedSession();
  }

  private void cancelCaptureTracking() {
    mMainHandler.removeCallbacks(mCaptureTimeoutRunnable);
    for (RNSharedElementTransitionItem item : mItems) {
      item.cancelRequests();
      item.clearCaptureDeadline();
    }
  }

  private void resetReadiness() {
    mStartReadyEmitted = false;
    mEndReadyEmitted = false;
    mReadyEmitted = false;
  }

  private void updateLifecycle() {
    if (!mActive || !mInitialLayoutPassCompleted) return;
    RNSharedElementTransitionItem startItem = mItems.get(Item.START.getValue());
    RNSharedElementTransitionItem endItem = mItems.get(Item.END.getValue());
    boolean startPresent = startItem.getNode() != null;
    boolean endPresent = endItem.getNode() != null;
    boolean startReady = isItemReady(startItem);
    boolean endReady = isItemReady(endItem);

    if (startPresent && startReady && !mStartReadyEmitted) {
      mStartReadyEmitted = true;
      queueLifecycle("start-ready", "");
    }
    if (endPresent && endReady && !mEndReadyEmitted) {
      mEndReadyEmitted = true;
      queueLifecycle("end-ready", "");
    }
    boolean lifecycleReady = isSessionReady();
    if (lifecycleReady && !mReadyEmitted) {
      mReadyEmitted = true;
      queueLifecycle("ready", "");
    }
  }

  private void restoreEndpoints(boolean acknowledge) {
    cancelCaptureTracking();
    for (RNSharedElementTransitionItem item : mItems) item.setHidden(false);
    hideRenderer();
    if (!mRestoredEmitted) {
      mRestoredEmitted = true;
      if (acknowledge) queueLifecycle("restored", "");
    }
  }

  private void showRenderer() {
    // A fixed full-screen hardware layer gives the moving native children an
    // isolated transparent composition surface. This prevents Android partial
    // damage buffers from briefly erasing unrelated Fabric siblings under load.
    if (getLayerType() != View.LAYER_TYPE_HARDWARE) {
      setLayerType(View.LAYER_TYPE_HARDWARE, null);
    }
    setVisibility(VISIBLE);
  }

  private void hideRenderer() {
    mSurfaceView.reset();
    setVisibility(INVISIBLE);
    if (getLayerType() != View.LAYER_TYPE_NONE) {
      setLayerType(View.LAYER_TYPE_NONE, null);
    }
  }

  private static final class IdentitySnapshot {
    final int nodeHandle;
    final int surfaceId;
    final int mountGeneration;

    IdentitySnapshot(int nodeHandle, int surfaceId, int mountGeneration) {
      this.nodeHandle = nodeHandle;
      this.surfaceId = surfaceId;
      this.mountGeneration = mountGeneration;
    }
  }

  private static final class LifecycleSnapshot {
    final int eventSurfaceId;
    final int viewTag;
    final int transitionId;
    final String phase;
    final String reason;
    final IdentitySnapshot startIdentity;
    final IdentitySnapshot endIdentity;

    LifecycleSnapshot(
            int eventSurfaceId,
            int viewTag,
            int transitionId,
            String phase,
            String reason,
            IdentitySnapshot startIdentity,
            IdentitySnapshot endIdentity) {
      this.eventSurfaceId = eventSurfaceId;
      this.viewTag = viewTag;
      this.transitionId = transitionId;
      this.phase = phase;
      this.reason = reason;
      this.startIdentity = startIdentity;
      this.endIdentity = endIdentity;
    }
  }

  private static IdentitySnapshot identitySnapshot(RNSharedElementTransitionItem item) {
    RNSharedElementNode node = item.getNode();
    if (node == null) {
      return new IdentitySnapshot(0, 0, 0);
    }
    RNSharedElementNodeKey key = node.getKey();
    return new IdentitySnapshot(key.reactTag, key.surfaceId, key.mountGeneration);
  }

  private static WritableMap identityData(IdentitySnapshot snapshot) {
    WritableMap identity = Arguments.createMap();
    identity.putInt("nodeHandle", snapshot.nodeHandle);
    identity.putInt("surfaceId", snapshot.surfaceId);
    identity.putInt("mountGeneration", snapshot.mountGeneration);
    return identity;
  }

  private static WritableMap lifecycleData(LifecycleSnapshot snapshot) {
    WritableMap eventData = Arguments.createMap();
    eventData.putInt("transitionId", snapshot.transitionId);
    eventData.putString("phase", snapshot.phase);
    eventData.putString("reason", snapshot.reason);
    eventData.putMap("startNode", identityData(snapshot.startIdentity));
    eventData.putMap("endNode", identityData(snapshot.endIdentity));
    return eventData;
  }

  private void dispatchLifecycle(LifecycleSnapshot snapshot) {
    ReactContext reactContext = (ReactContext) getContext();
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(
            reactContext,
            snapshot.viewTag);
    if (dispatcher == null) return;
    dispatcher.dispatchEvent(new OnSharedElementLifecycleEvent(
            snapshot.eventSurfaceId,
            snapshot.viewTag,
            lifecycleData(snapshot)));
  }

  private LifecycleSnapshot currentLifecycleSnapshot(String phase, String reason) {
    int viewTag = getId();
    if (viewTag == View.NO_ID) return null;
    return new LifecycleSnapshot(
            UIManagerHelper.getSurfaceId(this),
            viewTag,
            mTransitionId,
            phase,
            reason,
            identitySnapshot(mItems.get(Item.START.getValue())),
            identitySnapshot(mItems.get(Item.END.getValue())));
  }

  private void queueLifecycle(String phase, String reason) {
    LifecycleSnapshot snapshot = currentLifecycleSnapshot(phase, reason);
    if (snapshot == null) return;
    mPendingLifecycle.add(snapshot);
    if (mLifecycleDrainScheduled) return;
    mLifecycleDrainScheduled = mMainHandler.post(mLifecycleDrainRunnable);
    if (!mLifecycleDrainScheduled) mPendingLifecycle.clear();
  }

  private void drainLifecycle() {
    LifecycleSnapshot snapshot;
    while ((snapshot = mPendingLifecycle.poll()) != null) {
      dispatchLifecycle(snapshot);
    }
    mLifecycleDrainScheduled = false;
  }

  private void cancelPendingLifecycle() {
    mMainHandler.removeCallbacks(mLifecycleDrainRunnable);
    mPendingLifecycle.clear();
    mLifecycleDrainScheduled = false;
  }

  static private RectF getClipInsets(RectF out, RectF layout, RectF clippedLayout) {
    out.set(
            clippedLayout.left - layout.left,
            clippedLayout.top - layout.top,
            layout.right - clippedLayout.right,
            layout.bottom - clippedLayout.bottom
    );
    return out;
  }

  static private RectF getInterpolatedClipInsets(
          RectF clipInsets,
          RectF interpolatedLayout,
          RectF startClipInsets,
          RectF startClippedLayout,
          RectF endClipInsets,
          RectF endClippedLayout,
          float position) {

    // Top
    if ((endClipInsets.top == 0) && (startClipInsets.top != 0) && (startClippedLayout.top <= endClippedLayout.top)) {
      clipInsets.top = Math.max(0, startClippedLayout.top - interpolatedLayout.top);
    } else if ((startClipInsets.top == 0) && (endClipInsets.top != 0) && (endClippedLayout.top <= startClippedLayout.top)) {
      clipInsets.top = Math.max(0, endClippedLayout.top - interpolatedLayout.top);
    } else {
      clipInsets.top = (startClipInsets.top + ((endClipInsets.top - startClipInsets.top) * position));
    }

    // Bottom
    if ((endClipInsets.bottom == 0) && (startClipInsets.bottom != 0) && (startClippedLayout.bottom >= endClippedLayout.bottom)) {
      clipInsets.bottom = Math.max(0, interpolatedLayout.bottom - startClippedLayout.bottom);
    } else if ((startClipInsets.bottom == 0) && (endClipInsets.bottom != 0) && (endClippedLayout.bottom >= startClippedLayout.bottom)) {
      clipInsets.bottom = Math.max(0, interpolatedLayout.bottom - endClippedLayout.bottom);
    } else {
      clipInsets.bottom = (startClipInsets.bottom + ((endClipInsets.bottom - startClipInsets.bottom) * position));
    }

    // Left
    if ((endClipInsets.left == 0) && (startClipInsets.left != 0) && (startClippedLayout.left <= endClippedLayout.left)) {
      clipInsets.left = Math.max(0, startClippedLayout.left - interpolatedLayout.left);
    } else if ((startClipInsets.left == 0) && (endClipInsets.left != 0) && (endClippedLayout.left <= startClippedLayout.left)) {
      clipInsets.left = Math.max(0, endClippedLayout.left - interpolatedLayout.left);
    } else {
      clipInsets.left = (startClipInsets.left + ((endClipInsets.left - startClipInsets.left) * position));
    }

    // Right
    if ((endClipInsets.right == 0) && (startClipInsets.right != 0) && (startClippedLayout.right >= endClippedLayout.right)) {
      clipInsets.right = Math.max(0, interpolatedLayout.right - startClippedLayout.right);
    } else if ((startClipInsets.right == 0) && (endClipInsets.right != 0) && (endClippedLayout.right >= startClippedLayout.right)) {
      clipInsets.right = Math.max(0, interpolatedLayout.right - endClippedLayout.right);
    } else {
      clipInsets.right = (startClipInsets.right + ((endClipInsets.right - startClipInsets.right) * position));
    }

    return clipInsets;
  }

  private void fireMeasureEvent(
          String name,
          RNSharedElementTransitionItem item,
          RectF layout,
          RectF clippedLayout,
          RectF contentLayout) {
    ReactContext reactContext = (ReactContext) getContext();
    RNSharedElementStyle style = item.getStyle();
    RNSharedElementContent content = item.getContent();

    WritableMap layoutData = Arguments.createMap();
    layoutData.putDouble("x", PixelUtil.toDIPFromPixel(layout.left - mParentOffset[0]));
    layoutData.putDouble("y", PixelUtil.toDIPFromPixel(layout.top - mParentOffset[1]));
    layoutData.putDouble("width", PixelUtil.toDIPFromPixel(layout.width()));
    layoutData.putDouble("height", PixelUtil.toDIPFromPixel(layout.height()));
    layoutData.putDouble("visibleX", PixelUtil.toDIPFromPixel(clippedLayout.left - mParentOffset[0]));
    layoutData.putDouble("visibleY", PixelUtil.toDIPFromPixel(clippedLayout.top - mParentOffset[1]));
    layoutData.putDouble("visibleWidth", PixelUtil.toDIPFromPixel(clippedLayout.width()));
    layoutData.putDouble("visibleHeight", PixelUtil.toDIPFromPixel(clippedLayout.height()));
    layoutData.putDouble("contentX", PixelUtil.toDIPFromPixel(contentLayout.left - mParentOffset[0]));
    layoutData.putDouble("contentY", PixelUtil.toDIPFromPixel(contentLayout.top - mParentOffset[1]));
    layoutData.putDouble("contentWidth", PixelUtil.toDIPFromPixel(contentLayout.width()));
    layoutData.putDouble("contentHeight", PixelUtil.toDIPFromPixel(contentLayout.height()));

    // Frozen MeasureEvent contract: style carries a SINGULAR `borderRadius`
    // (representative / top-left corner). The per-corner radii are used only
    // inside native interpolation and are never surfaced in this event.
    WritableMap styleData = Arguments.createMap();
    styleData.putDouble("borderRadius", PixelUtil.toDIPFromPixel(style.borderTopLeftRadius));

    WritableMap eventData = Arguments.createMap();
    eventData.putString("node", name);
    eventData.putMap("layout", layoutData);
    eventData.putString("contentType", content != null ? content.getContentType() : "none");
    eventData.putMap("style", styleData);

    // Dispatch through Fabric's EventDispatcher. The native event name "topMeasureNode" is
    // mapped back to the JS "onMeasureNode" handler by the generated component manager.
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(reactContext, getId());
    if (dispatcher != null) {
      dispatcher.dispatchEvent(new OnMeasureNodeEvent(
              UIManagerHelper.getSurfaceId(this),
              getId(),
              eventData));
    }
  }
}
