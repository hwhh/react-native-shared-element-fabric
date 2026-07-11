package com.ijzerenhein.sharedelement;

import androidx.annotation.NonNull;

import java.util.*;

import com.facebook.react.ReactPackage;
import com.facebook.react.bridge.NativeModule;
import com.facebook.react.bridge.ReactApplicationContext;
import com.facebook.react.uimanager.ViewManager;

public class RNSharedElementPackage implements ReactPackage {
  private final RNSharedElementRegistry registry = new RNSharedElementRegistry();
  private RNSharedElementNodeManager nodeManager;

  private synchronized RNSharedElementNodeManager getNodeManager(
      ReactApplicationContext reactContext) {
    if (nodeManager == null) {
      nodeManager = new RNSharedElementNodeManager(reactContext, registry);
    }
    return nodeManager;
  }

  @NonNull
  @Override
  public List<NativeModule> createNativeModules(@NonNull ReactApplicationContext reactContext) {
    return Collections.singletonList(new RNSharedElementModule(reactContext));
  }

  @NonNull
  @Override
  public List<ViewManager> createViewManagers(@NonNull ReactApplicationContext reactContext) {
    return Arrays.asList(
        new RNSharedElementHostManager(reactContext, registry),
        new RNSharedElementTransitionManager(
            reactContext,
            registry,
            getNodeManager(reactContext)));
  }
}
