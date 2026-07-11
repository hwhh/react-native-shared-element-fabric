package com.ijzerenhein.sharedelement;

import androidx.annotation.NonNull;

import com.facebook.react.bridge.Arguments;
import com.facebook.react.bridge.WritableMap;
import com.facebook.react.uimanager.events.Event;
import com.facebook.react.uimanager.events.RCTEventEmitter;

final class OnSharedElementNodeEvent extends Event<OnSharedElementNodeEvent> {
  static final String EVENT_NAME = "topSharedElementNode";

  private final int generation;

  OnSharedElementNodeEvent(int surfaceId, int reactTag, int generation) {
    super(surfaceId, reactTag);
    this.generation = generation;
  }

  @NonNull
  @Override
  public String getEventName() {
    return EVENT_NAME;
  }

  @Override
  public boolean canCoalesce() {
    return false;
  }

  @Override
  protected WritableMap getEventData() {
    WritableMap event = Arguments.createMap();
    event.putInt("nodeHandle", getViewTag());
    event.putInt("surfaceId", getSurfaceId());
    event.putInt("mountGeneration", generation);
    return event;
  }

  @Override
  public void dispatch(@NonNull RCTEventEmitter eventEmitter) {
    eventEmitter.receiveEvent(getViewTag(), getEventName(), getEventData());
  }
}
