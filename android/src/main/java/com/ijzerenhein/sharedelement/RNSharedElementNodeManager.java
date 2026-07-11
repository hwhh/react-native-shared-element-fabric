package com.ijzerenhein.sharedelement;

import java.util.Map;
import java.util.HashMap;

import android.view.View;
import android.content.Context;

import androidx.annotation.Nullable;

import com.facebook.react.bridge.ReactContext;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.uimanager.NativeViewHierarchyManager;

class RNSharedElementNodeManager {
  private static RNSharedElementNodeManager sSharedInstance;

  private final Map<Integer, RNSharedElementNode> mNodes = new HashMap<>();
  private NativeViewHierarchyManager mNativeViewHierarchyManager;
  private final Context mContext;

  RNSharedElementNodeManager(Context context) {
    mContext = context;
  }

  /**
   * Single shared node registry. Both the configure module and the (new-arch)
   * view manager resolve the same instance so nodes de-duplicate by React tag
   * across the two transition views. Uses the application context to avoid
   * retaining an Activity across React reloads.
   */
  static synchronized RNSharedElementNodeManager getSharedInstance(Context context) {
    if (sSharedInstance == null) {
      sSharedInstance = new RNSharedElementNodeManager(context.getApplicationContext());
    }
    return sSharedInstance;
  }

  void setNativeViewHierarchyManager(NativeViewHierarchyManager nativeViewHierarchyManager) {
    mNativeViewHierarchyManager = nativeViewHierarchyManager;
  }

  NativeViewHierarchyManager getNativeViewHierarchyManager() {
    return mNativeViewHierarchyManager;
  }

  RNSharedElementNode acquire(int reactTag, View view, boolean isParent, View ancestor, ReadableMap styleConfig) {
    return acquire(null, reactTag, view, isParent, ancestor, styleConfig);
  }

  RNSharedElementNode acquire(@Nullable ReactContext reactContext, int reactTag, View view, boolean isParent, View ancestor, ReadableMap styleConfig) {
    synchronized (mNodes) {
      RNSharedElementNode node = mNodes.get(reactTag);
      if (node != null) {
        node.addRef();
        // Heal a node de-duplicated before its views were mounted (Fabric race):
        // a later prop application may carry the now-mounted view/ancestor.
        node.resolveOnMount(view, ancestor);
        return node;
      }
      node = new RNSharedElementNode(mContext, reactContext, reactTag, view, isParent, ancestor, styleConfig);
      mNodes.put(reactTag, node);
      return node;
    }
  }

  int release(RNSharedElementNode node) {
    synchronized (mNodes) {
      int refCount = node.releaseRef();
      if (refCount == 0) {
        mNodes.remove(node.getReactTag());
      }
      return refCount;
    }
  }
}