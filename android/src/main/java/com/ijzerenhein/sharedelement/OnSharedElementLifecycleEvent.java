package com.ijzerenhein.sharedelement;

import androidx.annotation.Nullable;

import com.facebook.react.bridge.WritableMap;
import com.facebook.react.uimanager.events.Event;

final class OnSharedElementLifecycleEvent extends Event<OnSharedElementLifecycleEvent> {
  static final String EVENT_NAME = "topLifecycle";

  private final WritableMap eventData;

  OnSharedElementLifecycleEvent(int surfaceId, int viewTag, WritableMap eventData) {
    super(surfaceId, viewTag);
    this.eventData = eventData;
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
    return eventData;
  }
}
