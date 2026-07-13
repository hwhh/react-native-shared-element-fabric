package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class RNSharedElementBitmapBudgetTest {
  @Test
  public void capsEveryArgbCaptureAtSixteenMiB() {
    RNSharedElementBitmapBudget.Size size =
        RNSharedElementBitmapBudget.fit(12_000, 9_000, 12_000, 9_000);

    assertTrue(size.pixels() <= RNSharedElementBitmapBudget.MAX_PIXELS);
    assertTrue(size.pixels() * 4L <= RNSharedElementBitmapBudget.MAX_ARGB_BYTES);
    assertEquals(4L * RNSharedElementBitmapBudget.MAX_PIXELS,
        RNSharedElementBitmapBudget.MAX_ARGB_BYTES);
  }

  @Test
  public void scalesLargeSourcesToRenderedAreaWithoutUpscaling() {
    RNSharedElementBitmapBudget.Size downsampled =
        RNSharedElementBitmapBudget.fit(8_000, 6_000, 400, 300);
    RNSharedElementBitmapBudget.Size small =
        RNSharedElementBitmapBudget.fit(100, 50, 1_000, 1_000);

    assertEquals(400, downsampled.width);
    assertEquals(300, downsampled.height);
    assertEquals(100, small.width);
    assertEquals(50, small.height);
  }

  @Test
  public void preservesAspectForMismatchedRenderedBounds() {
    RNSharedElementBitmapBudget.Size size =
        RNSharedElementBitmapBudget.fit(8_000, 1_000, 400, 300);

    assertTrue(size.pixels() <= 120_000L);
    assertTrue(Math.abs((size.width / (double) size.height) - 8.0) < 0.1);
  }
}
