package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class RNSharedElementClippingTest {
  @Test
  public void reactOverflowMatchesDispatchDrawClipping() {
    assertFalse(RNSharedElementClipping.hasNonVisibleOverflow(null));
    assertFalse(RNSharedElementClipping.hasNonVisibleOverflow("visible"));
    assertTrue(RNSharedElementClipping.hasNonVisibleOverflow("hidden"));
    assertTrue(RNSharedElementClipping.hasNonVisibleOverflow("scroll"));
  }
}
