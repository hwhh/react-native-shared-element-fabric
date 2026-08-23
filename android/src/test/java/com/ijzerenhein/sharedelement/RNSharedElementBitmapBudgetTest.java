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

  @Test
  public void honorsAnOptInHierarchyPixelBudgetWithoutRaisingTheHardCap() {
    RNSharedElementBitmapBudget.Size twoMegapixels =
        RNSharedElementBitmapBudget.fit(1_290, 2_796, 1_290, 2_796, 2_000_000L);
    RNSharedElementBitmapBudget.Size oversizedRequest =
        RNSharedElementBitmapBudget.fit(12_000, 9_000, 12_000, 9_000, 8_000_000L);
    RNSharedElementBitmapBudget.Size defaultRequest =
        RNSharedElementBitmapBudget.fit(1_290, 2_796, 1_290, 2_796, 0L);

    assertTrue(twoMegapixels.pixels() <= 2_000_000L);
    assertTrue(oversizedRequest.pixels() <= RNSharedElementBitmapBudget.MAX_PIXELS);
    assertEquals(1_290, defaultRequest.width);
    assertEquals(2_796, defaultRequest.height);
    assertEquals(2_097_152L, RNSharedElementBitmapBudget.DEFAULT_HIERARCHY_PIXELS);
  }

  @Test
  public void snapshotBudgetSupersamplesSmallEndpointsForGrowth() {
    RNSharedElementBitmapBudget.Size small =
        RNSharedElementBitmapBudget.fitSnapshot(288, 288);
    RNSharedElementBitmapBudget.Size fullScreen =
        RNSharedElementBitmapBudget.fitSnapshot(1_080, 2_400);

    // Small endpoints gain 2x linear headroom so magnified flights land crisp.
    assertEquals(576, small.width);
    assertEquals(576, small.height);
    // Endpoints beyond the headroom bound keep their 1:1 size.
    assertEquals(1_080, fullScreen.width);
    assertEquals(2_400, fullScreen.height);
    assertTrue(small.pixels() <= RNSharedElementBitmapBudget.MAX_HEADROOM_PIXELS);
  }

  @Test
  public void rasterHeadroomKeepsDecodedDetailWithoutUpscaling() {
    // A 1200x1200 decoded source rendered in a 300x300 tile keeps 2x linear.
    RNSharedElementBitmapBudget.Size headroom =
        RNSharedElementBitmapBudget.fitWithGrowthHeadroom(1_200, 1_200, 300, 300);
    assertEquals(600, headroom.width);
    assertEquals(600, headroom.height);

    // A raster source is never upscaled — that adds no detail.
    RNSharedElementBitmapBudget.Size small =
        RNSharedElementBitmapBudget.fitWithGrowthHeadroom(100, 50, 1_000, 1_000);
    assertEquals(100, small.width);
    assertEquals(50, small.height);

    // Never shrinks below what fit() keeps today (modulo rounding), and the
    // absolute budget still bounds everything.
    RNSharedElementBitmapBudget.Size fullScreen =
        RNSharedElementBitmapBudget.fitWithGrowthHeadroom(4_000, 3_000, 1_080, 2_400);
    assertTrue(fullScreen.pixels() >= 2_590_000L);
    assertTrue(fullScreen.pixels() <= RNSharedElementBitmapBudget.MAX_PIXELS);
  }
}
