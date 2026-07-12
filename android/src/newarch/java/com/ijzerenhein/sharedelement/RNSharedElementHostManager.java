package com.ijzerenhein.sharedelement;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.facebook.react.bridge.ReactApplicationContext;
import com.facebook.react.common.MapBuilder;
import com.facebook.react.uimanager.ThemedReactContext;
import com.facebook.react.uimanager.ViewManagerDelegate;
import com.facebook.react.uimanager.ViewGroupManager;
import com.facebook.react.viewmanagers.RNSharedElementHostManagerDelegate;
import com.facebook.react.viewmanagers.RNSharedElementHostManagerInterface;

import java.util.Map;

public final class RNSharedElementHostManager
    extends ViewGroupManager<RNSharedElementHostView>
    implements RNSharedElementHostManagerInterface<RNSharedElementHostView> {
  static final String REACT_CLASS = "RNSharedElementHost";

  private final RNSharedElementRegistry registry;
  private final RNSharedElementHostManagerDelegate<
      RNSharedElementHostView,
      RNSharedElementHostManager> delegate =
      new RNSharedElementHostManagerDelegate<>(this);

  RNSharedElementHostManager(
      ReactApplicationContext reactContext,
      RNSharedElementRegistry registry) {
    super(reactContext);
    this.registry = registry;
  }

  @Nullable
  @Override
  protected ViewManagerDelegate<RNSharedElementHostView> getDelegate() {
    return delegate;
  }

  @NonNull
  @Override
  public String getName() {
    return REACT_CLASS;
  }

  @NonNull
  @Override
  protected RNSharedElementHostView createViewInstance(ThemedReactContext context) {
    return new RNSharedElementHostView(context, registry);
  }

  @Nullable
  @Override
  public Map<String, Object> getExportedCustomDirectEventTypeConstants() {
    return MapBuilder.<String, Object>builder()
        .put(
            OnSharedElementNodeEvent.EVENT_NAME,
            MapBuilder.of("registrationName", "onSharedElementNode"))
        .build();
  }

  @Override
  public void onDropViewInstance(@NonNull RNSharedElementHostView view) {
    view.dispose();
    super.onDropViewInstance(view);
  }
}
