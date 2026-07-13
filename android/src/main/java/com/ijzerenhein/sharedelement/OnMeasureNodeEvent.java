package com.ijzerenhein.sharedelement;

import androidx.annotation.Nullable;

import com.facebook.react.bridge.WritableMap;
import com.facebook.react.uimanager.events.Event;

/**
 * Measure event dispatched by {@link RNSharedElementTransition} through the
 * {@link com.facebook.react.uimanager.events.EventDispatcher}.
 *
 * The native event name is "topMeasureNode". The Fabric manager maps it back
 * to the JS "onMeasureNode" handler through EventDispatcher.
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
