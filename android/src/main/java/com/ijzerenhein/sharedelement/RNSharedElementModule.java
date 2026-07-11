package com.ijzerenhein.sharedelement;

import androidx.annotation.NonNull;

import com.facebook.react.bridge.Promise;
import com.facebook.react.bridge.ReactApplicationContext;
import com.facebook.react.bridge.ReactContextBaseJavaModule;
import com.facebook.react.bridge.ReactMethod;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.uimanager.UIManagerModule;
import com.facebook.react.module.annotations.ReactModule;

@ReactModule(name = RNSharedElementModule.MODULE_NAME)
public class RNSharedElementModule extends ReactContextBaseJavaModule {
  // Frozen distinct name: the Fabric COMPONENT keeps "RNSharedElementTransition"
  // while this MODULE is "RNSharedElementTransitionModule". This sidesteps any
  // component/module registry collision under the New Architecture.
  public static final String MODULE_NAME = "RNSharedElementTransitionModule";
  // private final static String LOG_TAG = "RNSharedElementModule";

  private final RNSharedElementNodeManager mNodeManager;

  public RNSharedElementModule(ReactApplicationContext reactContext) {
    super(reactContext);
    // Shared instance so the module and the (new-arch) view manager resolve the
    // SAME node registry, de-duplicating nodes by React tag across both.
    mNodeManager = RNSharedElementNodeManager.getSharedInstance(reactContext);
  }

  @NonNull
  @Override
  public String getName() {
    return MODULE_NAME;
  }

  RNSharedElementNodeManager getNodeManager() {
    return mNodeManager;
  }

  @ReactMethod
  public void configure(final ReadableMap config, final Promise promise) {

    // Store a reference to the Paper NativeViewHierarchyManager in the
    // node-manager, so start-/end-node resolution is efficient on the OLD
    // architecture. Under Fabric, node resolution moved to UIManagerHelper and
    // getNativeModule(UIManagerModule.class) returns null, so this is a
    // null-guarded no-op that still resolves(true) harmlessly.
    final ReactApplicationContext context = getReactApplicationContext();
    final UIManagerModule uiManager = context.getNativeModule(UIManagerModule.class);
    if (uiManager != null) {
      uiManager.prependUIBlock(mNodeManager::setNativeViewHierarchyManager);
    }

    promise.resolve(true);
  }
}