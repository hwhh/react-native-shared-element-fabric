package com.ijzerenhein.sharedelement;

import java.util.Iterator;
import java.util.Map;

import android.view.View;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.facebook.react.bridge.Arguments;
import com.facebook.react.bridge.ReactApplicationContext;
import com.facebook.react.bridge.ReactContext;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.bridge.UIManager;
import com.facebook.react.bridge.WritableArray;
import com.facebook.react.bridge.WritableMap;
import com.facebook.react.common.MapBuilder;
import com.facebook.react.uimanager.IllegalViewOperationException;
import com.facebook.react.uimanager.SimpleViewManager;
import com.facebook.react.uimanager.ThemedReactContext;
import com.facebook.react.uimanager.UIManagerHelper;
import com.facebook.react.uimanager.ViewManagerDelegate;
import com.facebook.react.uimanager.common.ViewUtil;
import com.facebook.react.viewmanagers.RNSharedElementTransitionManagerDelegate;
import com.facebook.react.viewmanagers.RNSharedElementTransitionManagerInterface;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

public class RNSharedElementTransitionManager extends SimpleViewManager<RNSharedElementTransition>
        implements RNSharedElementTransitionManagerInterface<RNSharedElementTransition> {
  public static final String REACT_CLASS = "RNSharedElementTransition";

  private final RNSharedElementTransitionManagerDelegate<RNSharedElementTransition, RNSharedElementTransitionManager> mDelegate =
          new RNSharedElementTransitionManagerDelegate<>(this);
  private final RNSharedElementRegistry registry;
  private final RNSharedElementNodeManager nodeManager;

  public RNSharedElementTransitionManager(
      ReactApplicationContext reactContext,
      RNSharedElementRegistry registry,
      RNSharedElementNodeManager nodeManager) {
    super();
    this.registry = registry;
    this.nodeManager = nodeManager;
  }

  @Nullable
  @Override
  protected ViewManagerDelegate<RNSharedElementTransition> getDelegate() {
    return mDelegate;
  }

  @NonNull
  @Override
  public String getName() {
    return REACT_CLASS;
  }

  @Nullable
  @Override
  public Map<String, Object> getExportedCustomDirectEventTypeConstants() {
    // The measure event is dispatched through the EventDispatcher as a DIRECT
    // event named "topMeasureNode". Map it to the JS "onMeasureNode" handler
    // to match the frozen DirectEventHandler contract.
    return MapBuilder.<String, Object>builder()
            .put(
                    OnMeasureNodeEvent.EVENT_NAME,
                    MapBuilder.of("registrationName", "onMeasureNode"))
            .put(
                    OnSharedElementLifecycleEvent.EVENT_NAME,
                    MapBuilder.of("registrationName", "onLifecycle"))
            .build();
  }

  @NonNull
  @Override
  public RNSharedElementTransition createViewInstance(ThemedReactContext reactContext) {
    return new RNSharedElementTransition(reactContext, nodeManager);
  }

  @Override
  public void onDropViewInstance(@NonNull RNSharedElementTransition view) {
    super.onDropViewInstance(view);
    view.releaseData();
  }

  @Override
  protected void onAfterUpdateTransaction(@NonNull RNSharedElementTransition view) {
    super.onAfterUpdateTransaction(view);
    view.commitPendingProps();
  }

  @Override
  public void setNodePosition(final RNSharedElementTransition view, final float nodePosition) {
    view.setNodePosition(nodePosition);
  }

  @Override
  public void setHubId(final RNSharedElementTransition view, @Nullable final String hubId) {
    // Single-clock progress fan-out (RNSharedElementProgressHub) is not
    // implemented on Android yet; the JS adapter keeps per-plane progress on
    // this platform. This override exists so the regenerated
    // RNSharedElementTransitionManagerInterface stays fully implemented.
  }

  @Override
  public void setTransitionId(final RNSharedElementTransition view, final int transitionId) {
    view.setPendingTransitionId(transitionId);
  }

  @Override
  public void setActive(final RNSharedElementTransition view, final boolean active) {
    view.setPendingActive(active);
  }

  @Override
  public void setRetainCapture(final RNSharedElementTransition view, final boolean retainCapture) {
    view.setPendingRetainCapture(retainCapture);
  }

  @Override
  public void setRefreshRetainedEnd(final RNSharedElementTransition view, final boolean refreshRetainedEnd) {
    view.setPendingRefreshRetainedEnd(refreshRetainedEnd);
  }

  @Override
  public void setConcealStart(final RNSharedElementTransition view, final boolean concealStart) {
    view.setPendingConcealStart(concealStart);
  }

  @Override
  public void setConcealEnd(final RNSharedElementTransition view, final boolean concealEnd) {
    view.setPendingConcealEnd(concealEnd);
  }

  @Override
  public void setAnimation(final RNSharedElementTransition view, final int animation) {
    view.setPendingAnimation(RNSharedElementNativeValues.enumValue(
        RNSharedElementAnimation.values(),
        animation,
        RNSharedElementAnimation.MOVE));
  }

  @Override
  public void setMoveContent(final RNSharedElementTransition view, final int moveContent) {
    view.setPendingMoveContent(RNSharedElementNativeValues.enumValue(
        RNSharedElementMoveContent.values(),
        moveContent,
        RNSharedElementMoveContent.START));
  }

  @Override
  public void setResize(final RNSharedElementTransition view, final int resize) {
    view.setResize(RNSharedElementNativeValues.enumValue(
        RNSharedElementResize.values(),
        resize,
        RNSharedElementResize.AUTO));
  }

  @Override
  public void setAlign(final RNSharedElementTransition view, final int align) {
    view.setAlign(RNSharedElementNativeValues.enumValue(
        RNSharedElementAlign.values(),
        align,
        RNSharedElementAlign.AUTO));
  }

  @Override
  public void setStartNode(final RNSharedElementTransition view, @Nullable final ReadableMap startNode) {
    setViewItem(view, RNSharedElementTransition.Item.START, startNode);
  }

  @Override
  public void setEndNode(final RNSharedElementTransition view, @Nullable final ReadableMap endNode) {
    setViewItem(view, RNSharedElementTransition.Item.END, endNode);
  }

  private void setViewItem(final RNSharedElementTransition view, RNSharedElementTransition.Item item, @Nullable final ReadableMap map) {
    if (map == null) return;
    if (!map.hasKey("node") || !map.hasKey("ancestor")) return;
    final ReadableMap nodeMap = map.getMap("node");
    final ReadableMap ancestorMap = map.getMap("ancestor");
    if (nodeMap == null || ancestorMap == null) return;

    int nodeHandle = nodeMap.getInt("nodeHandle");
    int ancestorHandle = ancestorMap.getInt("nodeHandle");
    int nodeSurfaceId = nodeMap.hasKey("surfaceId") ? nodeMap.getInt("surfaceId") : 0;
    int nodeGeneration = nodeMap.hasKey("mountGeneration") ? nodeMap.getInt("mountGeneration") : 0;
    int ancestorSurfaceId = ancestorMap.hasKey("surfaceId") ? ancestorMap.getInt("surfaceId") : 0;
    int ancestorGeneration = ancestorMap.hasKey("mountGeneration") ? ancestorMap.getInt("mountGeneration") : 0;
    // Frozen sentinel: nodeHandle == 0 means "no node" (real React tags are always > 0).
    // Clear the slot so a present->absent node releases its previous ref and drops
    // stale style/content, matching the iOS Fabric path. setItemNode(item, null) is
    // idempotent when the slot is already empty, so this adds no per-frame cost.
    if (nodeHandle == 0) {
      view.setPendingItemNode(item, null);
      return;
    }

    boolean isParent = nodeMap.hasKey("isParent") && nodeMap.getBoolean("isParent");
    int captureMode = nodeMap.hasKey("captureMode") ? nodeMap.getInt("captureMode") : 0;
    int hierarchyCapturePixelBudget = nodeMap.hasKey("hierarchyCapturePixelBudget")
        ? nodeMap.getInt("hierarchyCapturePixelBudget")
        : 0;
    // Frozen: nodeStyle is a JSON-encoded string under Fabric codegen.
    String nodeStyleJson = nodeMap.hasKey("nodeStyle") ? nodeMap.getString("nodeStyle") : null;
    ReadableMap styleConfig = jsonToReadableMap(nodeStyleJson);

    final ReactContext reactContext = (ReactContext) view.getContext();
    View nodeView = resolveView(
        reactContext,
        nodeSurfaceId,
        nodeHandle,
        nodeGeneration);
    View ancestorView = resolveView(
        reactContext,
        ancestorSurfaceId,
        ancestorHandle,
        ancestorGeneration);

    RNSharedElementNode node = view.getNodeManager().acquire(
        reactContext,
        nodeSurfaceId,
        nodeHandle,
        nodeGeneration,
        nodeView,
        isParent,
        captureMode,
        hierarchyCapturePixelBudget,
        ancestorSurfaceId,
        ancestorHandle,
        ancestorGeneration,
        ancestorView,
        styleConfig);
    view.setPendingItemNode(item, node);
  }

  /**
   * Fabric node resolution. Under the New Architecture mounted views live in the
   * Fabric mounting layer, not the Paper NativeViewHierarchyManager. Resolve them
   * through UIManagerHelper. A not-yet-mounted view resolves to null; the
   * RNSharedElementNode retry loop tolerates that and recovers.
   */
  @Nullable
  private View resolveView(
      final ReactContext reactContext,
      final int surfaceId,
      final int tag,
      final int generation) {
    if (tag <= 0) return null;
    if (generation > 0) {
      return registry.resolve(surfaceId, tag, generation);
    }
    try {
      UIManager uiManager = UIManagerHelper.getUIManager(reactContext, ViewUtil.getUIManagerType(tag));
      if (uiManager == null) return null;
      return uiManager.resolveView(tag);
    } catch (IllegalViewOperationException e) {
      return null;
    } catch (Exception e) {
      return null;
    }
  }

  // --- JSON string -> ReadableMap conversion -------------------------------
  // The freeform nodeStyle bag cannot be typed by codegen, so JS ships it as a
  // JSON-encoded string. Parse it back into a ReadableMap-equivalent that
  // RNSharedElementStyle can consume. Always returns a non-null map.

  @NonNull
  private static ReadableMap jsonToReadableMap(@Nullable final String json) {
    if (json == null || json.isEmpty()) {
      return Arguments.createMap();
    }
    try {
      return convertJsonToMap(new JSONObject(json));
    } catch (JSONException e) {
      return Arguments.createMap();
    }
  }

  @NonNull
  private static WritableMap convertJsonToMap(final JSONObject jsonObject) throws JSONException {
    WritableMap map = Arguments.createMap();
    Iterator<String> iterator = jsonObject.keys();
    while (iterator.hasNext()) {
      String key = iterator.next();
      Object value = jsonObject.get(key);
      if (value == JSONObject.NULL) {
        map.putNull(key);
      } else if (value instanceof JSONObject) {
        map.putMap(key, convertJsonToMap((JSONObject) value));
      } else if (value instanceof JSONArray) {
        map.putArray(key, convertJsonToArray((JSONArray) value));
      } else if (value instanceof Boolean) {
        map.putBoolean(key, (Boolean) value);
      } else if (value instanceof Number) {
        map.putDouble(key, ((Number) value).doubleValue());
      } else {
        map.putString(key, value.toString());
      }
    }
    return map;
  }

  @NonNull
  private static WritableArray convertJsonToArray(final JSONArray jsonArray) throws JSONException {
    WritableArray array = Arguments.createArray();
    for (int i = 0; i < jsonArray.length(); i++) {
      Object value = jsonArray.get(i);
      if (value == JSONObject.NULL) {
        array.pushNull();
      } else if (value instanceof JSONObject) {
        array.pushMap(convertJsonToMap((JSONObject) value));
      } else if (value instanceof JSONArray) {
        array.pushArray(convertJsonToArray((JSONArray) value));
      } else if (value instanceof Boolean) {
        array.pushBoolean((Boolean) value);
      } else if (value instanceof Number) {
        array.pushDouble(((Number) value).doubleValue());
      } else {
        array.pushString(value.toString());
      }
    }
    return array;
  }
}
