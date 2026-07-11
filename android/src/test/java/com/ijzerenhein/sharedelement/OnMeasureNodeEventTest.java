package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertFalse;

import org.junit.Test;

public class OnMeasureNodeEventTest {
  @Test
  public void endpointMeasurementsDoNotCoalesce() {
    OnMeasureNodeEvent event = new OnMeasureNodeEvent(1, 2, null);
    assertFalse(event.canCoalesce());
  }
}
