package com.ijzerenhein.sharedelement;

import androidx.annotation.NonNull;

import com.facebook.react.bridge.Promise;
import com.facebook.react.bridge.ReactApplicationContext;
import com.facebook.react.bridge.ReactContextBaseJavaModule;
import com.facebook.react.bridge.ReactMethod;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.module.annotations.ReactModule;

@ReactModule(name = RNSharedElementModule.MODULE_NAME)
public class RNSharedElementModule extends ReactContextBaseJavaModule {
  // Frozen distinct name: the Fabric COMPONENT keeps "RNSharedElementTransition"
  // while this MODULE is "RNSharedElementTransitionModule". This sidesteps any
  // component/module registry collision under the New Architecture.
  public static final String MODULE_NAME = "RNSharedElementTransitionModule";
  // private final static String LOG_TAG = "RNSharedElementModule";

  public RNSharedElementModule(ReactApplicationContext reactContext) {
    super(reactContext);
  }

  @NonNull
  @Override
  public String getName() {
    return MODULE_NAME;
  }

  @ReactMethod
  public void configure(final ReadableMap config, final Promise promise) {

    // The current resolver configuration is iOS-only. Android endpoint lookup
    // is driven by the Fabric host registry and never requests legacy UIManager.
    promise.resolve(true);
  }
}
