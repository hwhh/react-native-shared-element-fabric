package com.ijzerenhein.sharedelement;

import java.util.ArrayList;

import android.annotation.SuppressLint;
import android.os.Build;
import android.graphics.Canvas;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Color;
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
  // static private final String LOG_TAG = "RNSharedElementTransition";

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
  private RNSharedElementResize mResize = RNSharedElementResize.AUTO;
  private RNSharedElementAlign mAlign = RNSharedElementAlign.AUTO;
  private float mNodePosition = 0.0f;
  private int mTransitionId = 0;
  private boolean mActive = false;
  private boolean mSessionCommitted = false;
  private int mPendingTransitionId = 0;
  private boolean mHasPendingTransitionId = false;
  private boolean mPendingActive = false;
  private boolean mHasPendingActive = false;
  private boolean mStartReadyEmitted = false;
  private boolean mEndReadyEmitted = false;
  private boolean mReadyEmitted = false;
  private boolean mRestoredEmitted = true;
  private boolean mReactLayoutSet = false;
  private boolean mInitialLayoutPassCompleted = false;
  private boolean mInitialNodePositionSet = false;
  private final ArrayList<RNSharedElementTransitionItem> mItems = new ArrayList<>();
  private final RNSharedElementNode[] mPendingNodes = new RNSharedElementNode[2];
  private final boolean[] mHasPendingNode = new boolean[2];
  private final int[] mParentOffset = new int[2];
  // Reusable scratch rects, mutated and fully consumed within a single updateLayout
  // pass, to avoid per-frame heap allocations during the (per-frame) animation.
  private final RectF mStartClipInsets = new RectF();
  private final RectF mEndClipInsets = new RectF();
  private final RectF mInterpolatedClipInsets = new RectF();
  private final RectF mParentLayout = new RectF();
  private final RectF mHostLayout = new RectF();
  private final Rect mClipBounds = new Rect();
  private boolean mRequiresClipping = false;
  private final RNSharedElementView mStartView;
  private final RNSharedElementView mEndView;
  private int mInitialVisibleAncestorIndex = -1;

  public RNSharedElementTransition(ThemedReactContext context, RNSharedElementNodeManager nodeManager) {
    super(context);
    mNodeManager = nodeManager;
    setVisibility(INVISIBLE);
    mItems.add(new RNSharedElementTransitionItem(nodeManager, "start"));
    mItems.add(new RNSharedElementTransitionItem(nodeManager, "end"));

    mStartView = new RNSharedElementView(context);
    addView(mStartView);

    mEndView = new RNSharedElementView(context);
    addView(mEndView);
  }

  void releaseData() {
    restoreEndpoints();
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
    mItems.get(item.getValue()).setNode(node);
    resetReadiness();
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

  /**
   * Fabric does not guarantee the order in which generated prop setters run.
   * Commit session identity, activity, and both endpoint slots together after
   * the complete prop transaction so no intermediate session can hide content
   * or emit lifecycle events.
   */
  void commitPendingProps() {
    int nextTransitionId = mHasPendingTransitionId
            ? mPendingTransitionId
            : mTransitionId;
    boolean nextActive = mHasPendingActive ? mPendingActive : mActive;
    boolean transitionChanged = mSessionCommitted
            && nextTransitionId != mTransitionId;
    boolean activityChanged = mSessionCommitted && nextActive != mActive;
    boolean sessionChanged = !mSessionCommitted || transitionChanged || activityChanged;

    if (mSessionCommitted && mActive && (transitionChanged || !nextActive)) {
      // Restore and acknowledge the old session before adopting the new ID.
      restoreEndpoints();
    }

    mTransitionId = nextTransitionId;
    mActive = nextActive;
    mSessionCommitted = true;
    mHasPendingTransitionId = false;
    mHasPendingActive = false;

    boolean nodesChanged = false;
    for (int index = 0; index < mPendingNodes.length; index++) {
      if (!mHasPendingNode[index]) continue;
      RNSharedElementTransitionItem item = mItems.get(index);
      RNSharedElementNode node = mPendingNodes[index];
      nodesChanged |= item.getNode() != node;
      item.setNode(node);
      mPendingNodes[index] = null;
      mHasPendingNode[index] = false;
    }

    if (sessionChanged || nodesChanged) {
      mInitialVisibleAncestorIndex = -1;
      resetReadiness();
      if (sessionChanged) {
        for (RNSharedElementTransitionItem item : mItems) item.restartSession();
      }
    }

    if (!mActive) {
      // Inactive is a stable restored state, including the initial mount.
      for (RNSharedElementTransitionItem item : mItems) item.setHidden(false);
      hideRenderer();
      mRestoredEmitted = true;
      return;
    }

    if (sessionChanged) mRestoredEmitted = false;
    if (!sessionChanged && !nodesChanged) return;
    showRenderer();
    requestStylesAndContent(false);
    updateLayout();
    updateNodeVisibility();
    updateLifecycle();
  }

  void setAnimation(final RNSharedElementAnimation animation) {
    if (mAnimation != animation) {
      mAnimation = animation;
      updateLayout();
      updateNodeVisibility();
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
      //Log.d(LOG_TAG, "setNodePosition " + nodePosition + ", mInitialLayoutPassCompleted: " + mInitialLayoutPassCompleted);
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
    //Log.d(LOG_TAG, "dispatchDraw, mRequiresClipping: " + mRequiresClipping + ", width: " + getWidth() + ", height: " + getHeight());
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
    if (!mInitialLayoutPassCompleted && !force) return;
    for (final RNSharedElementTransitionItem item : mItems) {
      if (item.getNeedsStyle()) {
        item.setNeedsStyle(false);
        item.getNode().requestStyle(args -> {
          if (item.getNode() != args[1]) return;
          RNSharedElementStyle style = (RNSharedElementStyle) args[0];
          item.setStyle(style);
          updateLayout();
          updateNodeVisibility();
          updateLifecycle();
        });
      }
      if (item.getNeedsContent()) {
        item.setNeedsContent(false);
        item.getNode().requestContent(args -> {
          if (item.getNode() != args[1]) return;
          RNSharedElementContent content = (RNSharedElementContent) args[0];
          item.setContent(content);
          updateLayout();
          updateNodeVisibility();
          updateLifecycle();
        });
      }
    }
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
    // MOVE has semantic identity: it always renders START content. Capture
    // quality must never silently substitute the destination's pixels.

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

    // Get layout
    boolean startCompensate = mInitialVisibleAncestorIndex == 1;
    RectF startLayout = RNSharedElementStyle.normalizeLayout(startCompensate, startStyle, mParentOffset);
    Rect startFrame = (startStyle != null) ? startStyle.frame : RNSharedElementStyle.EMPTY_RECT;
    boolean endCompensate = mInitialVisibleAncestorIndex == 0;
    RectF endLayout = RNSharedElementStyle.normalizeLayout(endCompensate, endStyle, mParentOffset);
    Rect endFrame = (endStyle != null) ? endStyle.frame : RNSharedElementStyle.EMPTY_RECT;

    // Get clipped areas
    RectF startClippedLayout = RNSharedElementStyle.normalizeLayout(startCompensate, (startStyle != null) ? startItem.getClippedLayout() : RNSharedElementStyle.EMPTY_RECTF, startStyle, mParentOffset);
    RectF startClipInsets = getClipInsets(mStartClipInsets, startLayout, startClippedLayout);
    RectF endClippedLayout = RNSharedElementStyle.normalizeLayout(endCompensate, (endStyle != null) ? endItem.getClippedLayout() : RNSharedElementStyle.EMPTY_RECTF, endStyle, mParentOffset);
    RectF endClipInsets = getClipInsets(mEndClipInsets, endLayout, endClippedLayout);

    // Get interpolated layout
    RectF interpolatedLayout;
    RectF interpolatedClipInsets;
    RNSharedElementStyle interpolatedStyle;
    if ((startStyle != null) && (endStyle != null)) {
      interpolatedLayout = RNSharedElementStyle.getInterpolatedLayout(startLayout, endLayout, mNodePosition);
      interpolatedClipInsets = getInterpolatedClipInsets(mInterpolatedClipInsets, interpolatedLayout, startClipInsets, startClippedLayout, endClipInsets, endClippedLayout, mNodePosition);
      interpolatedStyle = RNSharedElementStyle.getInterpolatedStyle(startStyle, startLayout, endStyle, endLayout, mNodePosition);
    } else if (startStyle != null) {
      interpolatedLayout = startLayout;
      interpolatedStyle = startStyle;
      interpolatedClipInsets = startClipInsets;
    } else {
      if (!mInitialNodePositionSet) {
        mNodePosition = 1.0f;
        mInitialNodePositionSet = true;
      }
      interpolatedLayout = endLayout;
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
      parentLayout.set(startLayout);
      parentLayout.union(endLayout);
      mRequiresClipping = false;
    }

    //Log.d(LOG_TAG, "updateLayout: " + mNodePosition);

    // Fabric owns this host's absolute-fill frame. Resizing or translating that
    // managed view from a prop setter corrupts Android's RenderNode damage region
    // and can erase unrelated siblings for a frame. Keep the host fixed and move
    // only the two native-owned renderer children within its local coordinates.

    // Determine opacity
    float startAlpha = 1.0f;
    float endAlpha = 1.0f;
    switch (mAnimation) {
      case MOVE:
        startAlpha = interpolatedStyle.opacity;
        endAlpha = (startStyle == null) ? interpolatedStyle.opacity : 0.0f;
        break;
      case FADE:
        startAlpha = ((startStyle != null) ? startStyle.opacity : 1) * (1 - mNodePosition);
        endAlpha = ((endStyle != null) ? endStyle.opacity : 1) * mNodePosition;
        break;
      case FADE_IN:
        startAlpha = 0.0f;
        endAlpha = ((endStyle != null) ? endStyle.opacity : 1) * mNodePosition;
        break;
      case FADE_OUT:
        startAlpha = ((startStyle != null) ? startStyle.opacity : 1) * (1 - mNodePosition);
        endAlpha = 0.0f;
        break;
    }

    // Render the start view
    if (mAnimation != RNSharedElementAnimation.FADE_IN) {
      mStartView.updateViewAndDrawable(
              interpolatedLayout,
              mHostLayout,
              startLayout,
              startFrame,
              startContent,
              interpolatedStyle,
              startAlpha,
              mResize,
              mAlign,
              mNodePosition
      );
    }

    // Render the end view as well for the "cross-fade" animations
    if ((mAnimation == RNSharedElementAnimation.FADE)
            || (mAnimation == RNSharedElementAnimation.FADE_IN)
            || ((mAnimation == RNSharedElementAnimation.MOVE) && (startStyle == null))
    ) {
      mEndView.updateViewAndDrawable(
              interpolatedLayout,
              mHostLayout,
              endLayout,
              endFrame,
              endContent,
              interpolatedStyle,
              endAlpha,
              mResize,
              mAlign,
              mNodePosition
      );

      // Also apply a fade effect on the elevation. This reduces the shadow visibility
      // underneath the view which becomes visible when the transparency of the view
      // is set. This in turn makes the shadow very visible and gives the whole view
      // a "grayish" appearance. The following code tries to reduce that visual artefact.
      if (interpolatedStyle.elevation > 0) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
          // Color.argb here binds the (int alpha, int r, int g, int b) overload
          // (the 0,0,0 literals are ints), so the 0..1 float alpha must be scaled
          // to 0..255 — passing the raw float widens to 0/1 and collapses the
          // shadow fade to fully transparent for the whole flight.
          int startShadowAlpha = Math.round(startAlpha * 255.0f);
          int endShadowAlpha = Math.round(endAlpha * 255.0f);
          mStartView.setOutlineAmbientShadowColor(Color.argb(startShadowAlpha, 0, 0, 0));
          mStartView.setOutlineSpotShadowColor(Color.argb(startShadowAlpha, 0, 0, 0));
          mEndView.setOutlineAmbientShadowColor(Color.argb(endShadowAlpha, 0, 0, 0));
          mEndView.setOutlineSpotShadowColor(Color.argb(endShadowAlpha, 0, 0, 0));
        }
      }
    } else {
      mEndView.reset();
    }

    invalidate();

    // Fire events
    if ((startStyle != null) && (startContent != null) && !startItem.getHasCalledOnMeasure()) {
      startItem.setHasCalledOnMeasure(true);
      fireMeasureEvent("startNode", startItem, startLayout, startClippedLayout);
    }
    if ((endStyle != null) && (endContent != null) && !endItem.getHasCalledOnMeasure()) {
      endItem.setHasCalledOnMeasure(true);
      fireMeasureEvent("endNode", endItem, endLayout, endClippedLayout);
    }
  }

  private void updateNodeVisibility() {
    RNSharedElementTransitionItem startItem = mItems.get(Item.START.getValue());
    RNSharedElementTransitionItem endItem = mItems.get(Item.END.getValue());
    boolean startReady = isItemReady(startItem);
    boolean endReady = isItemReady(endItem);
    boolean hasEndpoint = startItem.getNode() != null || endItem.getNode() != null;
    boolean allPresentEndpointsReady = hasEndpoint
            && (startItem.getNode() == null || startReady)
            && (endItem.getNode() == null || endReady);

    for (RNSharedElementTransitionItem item : mItems) {
      boolean hidden = mActive && allPresentEndpointsReady && isItemReady(item);
      if (hidden && (mAnimation == RNSharedElementAnimation.FADE_IN) && item.getName().equals("start"))
        hidden = false;
      if (hidden && (mAnimation == RNSharedElementAnimation.FADE_OUT) && item.getName().equals("end"))
        hidden = false;
      item.setHidden(hidden);
    }
  }

  private static boolean isItemReady(RNSharedElementTransitionItem item) {
    return item.getNode() != null && item.getStyle() != null && item.getContent() != null;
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
    boolean startReady = isItemReady(startItem);
    boolean endReady = isItemReady(endItem);

    if (startReady && !mStartReadyEmitted) {
      mStartReadyEmitted = true;
      emitLifecycle("start-ready", "");
    }
    if (endReady && !mEndReadyEmitted) {
      mEndReadyEmitted = true;
      emitLifecycle("end-ready", "");
    }
    if (startReady && endReady && !mReadyEmitted) {
      mReadyEmitted = true;
      emitLifecycle("ready", "");
    }
  }

  private void restoreEndpoints() {
    for (RNSharedElementTransitionItem item : mItems) item.setHidden(false);
    hideRenderer();
    if (!mRestoredEmitted) {
      mRestoredEmitted = true;
      emitLifecycle("restored", "");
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
    mStartView.reset();
    mEndView.reset();
    setVisibility(INVISIBLE);
    if (getLayerType() != View.LAYER_TYPE_NONE) {
      setLayerType(View.LAYER_TYPE_NONE, null);
    }
  }

  private static WritableMap identityData(RNSharedElementTransitionItem item) {
    WritableMap identity = Arguments.createMap();
    RNSharedElementNode node = item.getNode();
    if (node == null) {
      identity.putInt("nodeHandle", 0);
      identity.putInt("surfaceId", 0);
      identity.putInt("mountGeneration", 0);
      return identity;
    }
    RNSharedElementNodeKey key = node.getKey();
    identity.putInt("nodeHandle", key.reactTag);
    identity.putInt("surfaceId", key.surfaceId);
    identity.putInt("mountGeneration", key.mountGeneration);
    return identity;
  }

  private void emitLifecycle(String phase, String reason) {
    if (getId() == View.NO_ID) return;
    ReactContext reactContext = (ReactContext) getContext();
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(
            reactContext,
            getId());
    if (dispatcher == null) return;

    WritableMap eventData = Arguments.createMap();
    eventData.putInt("transitionId", mTransitionId);
    eventData.putString("phase", phase);
    eventData.putString("reason", reason);
    eventData.putMap("startNode", identityData(mItems.get(Item.START.getValue())));
    eventData.putMap("endNode", identityData(mItems.get(Item.END.getValue())));
    dispatcher.dispatchEvent(new OnSharedElementLifecycleEvent(
            UIManagerHelper.getSurfaceId(this),
            getId(),
            eventData));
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

  private void fireMeasureEvent(String name, RNSharedElementTransitionItem item, RectF layout, RectF clippedLayout) {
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
    // TODO: intrinsic content (unclipped size & position of image)
    layoutData.putDouble("contentX", PixelUtil.toDIPFromPixel(layout.left - mParentOffset[0])); // TODO
    layoutData.putDouble("contentY", PixelUtil.toDIPFromPixel(layout.top - mParentOffset[1])); // TODO
    layoutData.putDouble("contentWidth", PixelUtil.toDIPFromPixel(layout.width())); // TODO
    layoutData.putDouble("contentHeight", PixelUtil.toDIPFromPixel(layout.height())); // TODO

    // Frozen MeasureEvent contract: style carries a SINGULAR `borderRadius`
    // (representative / top-left corner). The per-corner radii are used only
    // inside native interpolation and are never surfaced in this event.
    WritableMap styleData = Arguments.createMap();
    styleData.putDouble("borderRadius", PixelUtil.toDIPFromPixel(style.borderTopLeftRadius));

    WritableMap eventData = Arguments.createMap();
    eventData.putString("node", name);
    eventData.putMap("layout", layoutData);
    RNSharedElementDrawable.ViewType viewType = (content != null)
            ? RNSharedElementDrawable.getViewType(content.view, style)
            : RNSharedElementDrawable.ViewType.NONE;
    eventData.putString("contentType", viewType.getValue());
    eventData.putMap("style", styleData);

    // Dispatch through the EventDispatcher so it works on both the old (Paper)
    // and new (Fabric) architectures. The event name "topMeasureNode" is mapped
    // back to the JS "onMeasureNode" handler by the arch-specific view manager.
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(reactContext, getId());
    if (dispatcher != null) {
      dispatcher.dispatchEvent(new OnMeasureNodeEvent(
              UIManagerHelper.getSurfaceId(this),
              getId(),
              eventData));
    }
  }
}
