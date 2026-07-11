package com.ijzerenhein.sharedelement;

import com.facebook.react.bridge.ReactContext;
import com.facebook.react.uimanager.ThemedReactContext;
import com.facebook.react.uimanager.UIManagerHelper;
import com.facebook.react.uimanager.events.EventDispatcher;
import com.facebook.react.views.view.ReactViewGroup;

final class RNSharedElementHostView extends ReactViewGroup {
  private final RNSharedElementRegistry registry;
  private int surfaceId;
  private int generation;

  RNSharedElementHostView(
      ThemedReactContext context,
      RNSharedElementRegistry registry) {
    super(context);
    this.registry = registry;
  }

  @Override
  protected void onAttachedToWindow() {
    super.onAttachedToWindow();
    registerAndEmit();
  }

  @Override
  protected void onDetachedFromWindow() {
    unregister();
    super.onDetachedFromWindow();
  }

  void dispose() {
    unregister();
  }

  private void registerAndEmit() {
    if (generation != 0 || getId() <= 0) return;
    surfaceId = UIManagerHelper.getSurfaceId(this);
    generation = registry.register(surfaceId, getId(), this);

    ReactContext context = (ReactContext) getContext();
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(context, getId());
    if (dispatcher != null) {
      dispatcher.dispatchEvent(new OnSharedElementNodeEvent(surfaceId, getId(), generation));
    }
  }

  private void unregister() {
    if (generation == 0) return;
    registry.unregister(surfaceId, getId(), generation, this);
    surfaceId = 0;
    generation = 0;
  }
}
