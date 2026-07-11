package com.ijzerenhein.sharedelement;

import androidx.annotation.Nullable;

import com.facebook.react.bridge.WritableMap;
import com.facebook.react.uimanager.events.Event;

/**
 * Measure event dispatched by {@link RNSharedElementTransition} through the
 * {@link com.facebook.react.uimanager.events.EventDispatcher}.
 *
 * The native event name is "topMeasureNode". Both the old-arch view manager
 * (bubbling registration) and the new-arch view manager (direct registration)
 * map it back to the JS "onMeasureNode" handler. This EventDispatcher-based
 * path works on both the old (Paper) and new (Fabric) architectures.
 */
public class OnMeasureNodeEvent extends Event<OnMeasureNodeEvent> {
  public static final String EVENT_NAME = "topMeasureNode";

  private final WritableMap mEventData;

  public OnMeasureNodeEvent(int surfaceId, int viewTag, WritableMap eventData) {
    super(surfaceId, viewTag);
    mEventData = eventData;
  }

  @Override
  public String getEventName() {
    return EVENT_NAME;
  }

  @Override
  public boolean canCoalesce() {
    return false;
  }

  @Nullable
  @Override
  protected WritableMap getEventData() {
    return mEventData;
  }
}
