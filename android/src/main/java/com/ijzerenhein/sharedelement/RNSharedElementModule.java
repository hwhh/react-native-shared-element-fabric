package com.ijzerenhein.sharedelement;

import com.facebook.react.bridge.Promise;
import com.facebook.react.bridge.ReactApplicationContext;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.module.annotations.ReactModule;

@ReactModule(name = NativeRNSharedElementTransitionModuleSpec.NAME)
public final class RNSharedElementModule extends NativeRNSharedElementTransitionModuleSpec {

  public RNSharedElementModule(ReactApplicationContext reactContext) {
    super(reactContext);
  }

  @Override
  public void configure(final ReadableMap config, final Promise promise) {
    // The current resolver configuration is iOS-only. Android endpoint lookup
    // is driven by the Fabric host registry and never requests legacy UIManager.
    promise.resolve(true);
  }
}
