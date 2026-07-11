package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertSame;

import org.junit.Test;

public class RNSharedElementNativeValuesTest {
  @Test
  public void progressIsClampedToUnitInterval() {
    assertEquals(0.0f, RNSharedElementNativeValues.sanitizeProgress(-0.25f, 0.5f), 0.0f);
    assertEquals(0.25f, RNSharedElementNativeValues.sanitizeProgress(0.25f, 0.5f), 0.0f);
    assertEquals(1.0f, RNSharedElementNativeValues.sanitizeProgress(1.25f, 0.5f), 0.0f);
  }

  @Test
  public void nonFiniteProgressPreservesTheLastValidFrame() {
    assertEquals(0.4f, RNSharedElementNativeValues.sanitizeProgress(Float.NaN, 0.4f), 0.0f);
    assertEquals(0.4f, RNSharedElementNativeValues.sanitizeProgress(Float.POSITIVE_INFINITY, 0.4f), 0.0f);
    assertEquals(0.0f, RNSharedElementNativeValues.sanitizeProgress(Float.NaN, Float.NaN), 0.0f);
  }

  @Test
  public void invalidEnumIndicesUseTheDeclaredFallback() {
    assertSame(RNSharedElementAnimation.MOVE, RNSharedElementNativeValues.enumValue(
        RNSharedElementAnimation.values(), -1, RNSharedElementAnimation.MOVE));
    assertSame(RNSharedElementResize.AUTO, RNSharedElementNativeValues.enumValue(
        RNSharedElementResize.values(), Integer.MAX_VALUE, RNSharedElementResize.AUTO));
    assertSame(RNSharedElementAlign.AUTO, RNSharedElementNativeValues.enumValue(
        RNSharedElementAlign.values(), -1, RNSharedElementAlign.AUTO));
  }
}
