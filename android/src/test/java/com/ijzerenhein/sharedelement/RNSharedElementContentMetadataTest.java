package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class RNSharedElementContentMetadataTest {
  @Test
  public void rawImagesKeepIntrinsicGeometryAndDrawSeparateChrome() {
    RNSharedElementContentMetadata metadata = RNSharedElementContentMetadata.rawImage();

    assertEquals("image", metadata.kind.eventValue);
    assertTrue(metadata.usesIntrinsicGeometry);
    assertFalse(metadata.includesChrome);
    assertTrue(metadata.shouldDrawInterpolatedChrome());
  }

  @Test
  public void imageSnapshotsSuppressChromeWhileCompositeContentKeepsNativeChrome() {
    RNSharedElementContentMetadata image = RNSharedElementContentMetadata.snapshotImage();
    RNSharedElementContentMetadata composite = RNSharedElementContentMetadata.compositeContent();

    assertEquals("snapshotImage", image.kind.eventValue);
    assertEquals("snapshotView", composite.kind.eventValue);
    assertTrue(image.includesChrome);
    assertFalse(composite.includesChrome);
    assertFalse(image.usesIntrinsicGeometry);
    assertFalse(composite.usesIntrinsicGeometry);
    assertFalse(image.shouldDrawInterpolatedChrome());
    assertTrue(composite.shouldDrawInterpolatedChrome());
  }

  @Test
  public void inseparableLeafSnapshotsExplicitlyOwnTheirChrome() {
    RNSharedElementContentMetadata metadata = RNSharedElementContentMetadata.leafSnapshot();

    assertEquals("snapshotView", metadata.kind.eventValue);
    assertTrue(metadata.includesChrome);
    assertFalse(metadata.usesIntrinsicGeometry);
    assertFalse(metadata.shouldDrawInterpolatedChrome());
  }

  @Test
  public void plainViewsHaveNoPixelsButRetainInterpolatedChrome() {
    RNSharedElementContentMetadata metadata = RNSharedElementContentMetadata.plain();

    assertEquals("view", metadata.kind.eventValue);
    assertFalse(metadata.includesChrome);
    assertFalse(metadata.usesIntrinsicGeometry);
    assertTrue(metadata.shouldDrawInterpolatedChrome());
  }
}
