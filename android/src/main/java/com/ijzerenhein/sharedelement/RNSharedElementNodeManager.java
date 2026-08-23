package com.ijzerenhein.sharedelement;

import android.content.Context;
import android.view.View;

import androidx.annotation.Nullable;

import com.facebook.react.bridge.ReactContext;
import com.facebook.react.bridge.ReadableMap;

import java.util.HashMap;
import java.util.Map;

/** React-host scoped cache keyed by the complete mounted endpoint tuple. */
final class RNSharedElementNodeManager {
  private final Map<RNSharedElementNodeKey, RNSharedElementNode> nodes = new HashMap<>();
  private final Context context;
  private final RNSharedElementRegistry registry;

  RNSharedElementNodeManager(Context context, RNSharedElementRegistry registry) {
    this.context = context.getApplicationContext();
    this.registry = registry;
  }

  RNSharedElementNode acquire(
      @Nullable ReactContext reactContext,
      int surfaceId,
      int reactTag,
      int mountGeneration,
      @Nullable View view,
      boolean isParent,
      int captureMode,
      int hierarchyCapturePixelBudget,
      int ancestorSurfaceId,
      int ancestorTag,
      int ancestorGeneration,
      @Nullable View ancestor,
      ReadableMap styleConfig) {
    RNSharedElementNodeKey key = new RNSharedElementNodeKey(
        surfaceId,
        reactTag,
        mountGeneration,
        isParent,
        captureMode,
        hierarchyCapturePixelBudget,
        ancestorSurfaceId,
        ancestorTag,
        ancestorGeneration);
    synchronized (nodes) {
      RNSharedElementNode node = nodes.get(key);
      if (node != null) {
        node.addRef();
        node.resolveOnMount(view, ancestor, styleConfig);
        return node;
      }
      node = new RNSharedElementNode(
          context,
          reactContext,
          registry,
          key,
          view,
          ancestor,
          styleConfig);
      nodes.put(key, node);
      return node;
    }
  }

  int release(RNSharedElementNode node) {
    synchronized (nodes) {
      int refCount = node.releaseRef();
      if (refCount == 0) nodes.remove(node.getKey(), node);
      return refCount;
    }
  }
}
