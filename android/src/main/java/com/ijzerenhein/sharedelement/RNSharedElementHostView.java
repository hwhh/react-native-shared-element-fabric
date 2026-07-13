package com.ijzerenhein.sharedelement;

import com.facebook.react.bridge.ReactContext;
import com.facebook.react.uimanager.ThemedReactContext;
import com.facebook.react.uimanager.UIManagerHelper;
import com.facebook.react.uimanager.events.EventDispatcher;
import com.facebook.react.views.view.ReactViewGroup;

final class RNSharedElementHostView extends ReactViewGroup {
  private final RNSharedElementRegistry registry;
  private final Runnable emitRegistrationEvent = this::emitRegistrationIfPossible;
  private int surfaceId;
  private int reactTag;
  private int generation;
  private int emittedGeneration;
  private int visibilityLeaseCount;
  private float requestedAlpha = 1.0f;

  RNSharedElementHostView(
      ThemedReactContext context,
      RNSharedElementRegistry registry) {
    super(context);
    this.registry = registry;
  }

  @Override
  protected void onAttachedToWindow() {
    super.onAttachedToWindow();
    registerAndScheduleEmit();
  }

  @Override
  protected void onDetachedFromWindow() {
    clearPublishedRegistration();
    super.onDetachedFromWindow();
  }

  void dispose() {
    clearVisibilityLeases();
    releaseRegistration();
  }

  @Override
  public void setAlpha(float alpha) {
    requestedAlpha = alpha;
    super.setAlpha(visibilityLeaseCount > 0 ? 0.0f : alpha);
  }

  /** Declarative alpha, independent of a transition-owned visibility lease. */
  float getRequestedAlpha() {
    return requestedAlpha;
  }

  void acquireVisibilityLease() {
    visibilityLeaseCount++;
    if (visibilityLeaseCount != 1) return;
    requestedAlpha = super.getAlpha();
    super.setAlpha(0.0f);
  }

  void releaseVisibilityLease() {
    if (visibilityLeaseCount == 0) return;
    visibilityLeaseCount--;
    if (visibilityLeaseCount == 0) super.setAlpha(requestedAlpha);
  }

  private void clearVisibilityLeases() {
    if (visibilityLeaseCount == 0) return;
    visibilityLeaseCount = 0;
    super.setAlpha(requestedAlpha);
  }

  private void registerAndScheduleEmit() {
    int nextReactTag = getId();
    if (nextReactTag <= 0) return;
    int nextSurfaceId = UIManagerHelper.getSurfaceId(this);

    // Window attachment is availability, not identity. Native-stack may
    // temporarily detach and re-attach the same Fabric view while a transition
    // still owns its exact node identity. Only a recycled view, or a real
    // surface/tag change, receives a new mount generation.
    if (generation != 0
        && (surfaceId != nextSurfaceId || reactTag != nextReactTag)) {
      clearVisibilityLeases();
      releaseRegistration();
    }
    if (generation == 0) {
      surfaceId = nextSurfaceId;
      reactTag = nextReactTag;
      generation = registry.register(surfaceId, reactTag, this);
    }

    // onAttachedToWindow can run in the middle of a Fabric mount batch, before
    // an UPDATE_EVENT_EMITTER instruction replaces the previous ShadowNode's
    // disabled emitter. Wait until that batch has completed so a re-attached
    // native-stack screen re-publishes its lifetime-stable identity to the
    // current React component.
    removeCallbacks(emitRegistrationEvent);
    post(emitRegistrationEvent);
  }

  private void emitRegistrationIfPossible() {
    if (generation == 0
        || emittedGeneration == generation
        || !isAttachedToWindow()) return;
    ReactContext context = (ReactContext) getContext();
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(context, reactTag);
    if (dispatcher != null) {
      dispatcher.dispatchEvent(new OnSharedElementNodeEvent(surfaceId, reactTag, generation));
      emittedGeneration = generation;
    }
  }

  private void clearPublishedRegistration() {
    removeCallbacks(emitRegistrationEvent);
    if (generation == 0) return;
    ReactContext context = (ReactContext) getContext();
    EventDispatcher dispatcher = UIManagerHelper.getEventDispatcherForReactTag(context, reactTag);
    if (dispatcher != null && emittedGeneration == generation) {
      // Keep the event target as the mounted Fabric tag while clearing the identity payload.
      // JS can then mark this exact host identity temporarily unavailable.
      dispatcher.dispatchEvent(new OnSharedElementNodeEvent(
              surfaceId,
              reactTag,
              0,
              0,
              0));
    }
    emittedGeneration = 0;
  }

  private void releaseRegistration() {
    clearPublishedRegistration();
    if (generation == 0) return;
    registry.unregister(surfaceId, reactTag, generation, this);
    surfaceId = 0;
    reactTag = 0;
    generation = 0;
  }
}
