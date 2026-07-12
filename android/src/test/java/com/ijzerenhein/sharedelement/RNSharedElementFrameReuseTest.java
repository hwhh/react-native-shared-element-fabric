package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertSame;

import org.junit.Test;

public class RNSharedElementFrameReuseTest {
  @Test
  public void evaluatorReusesEveryOutputAndScratchRectangle() {
    RNSharedElementFrameState frame = new RNSharedElementFrameState();
    RNSharedElementFrameState.Rect container = frame.container;
    RNSharedElementFrameState.Rect startContent = frame.startContent;
    RNSharedElementFrameState.Rect endContent = frame.endContent;
    RNSharedElementFrameState.Rect scratchStart = frame.scratchStart;
    RNSharedElementFrameState.Rect scratchEnd = frame.scratchEnd;
    RNSharedElementFrameState.Rect start = new RNSharedElementFrameState.Rect()
            .set(0.0f, 0.0f, 100.0f, 80.0f);
    RNSharedElementFrameState.Rect end = new RNSharedElementFrameState.Rect()
            .set(30.0f, 50.0f, 330.0f, 250.0f);
    RNSharedElementGeometry.ContentSpec startSpec = new RNSharedElementGeometry.ContentSpec().set(
            640.0f,
            480.0f,
            RNSharedElementGeometry.ContentMode.CONTAIN,
            RNSharedElementGeometry.ContentMode.COVER);
    RNSharedElementGeometry.ContentSpec endSpec = new RNSharedElementGeometry.ContentSpec().set(
            1200.0f,
            800.0f,
            RNSharedElementGeometry.ContentMode.COVER,
            RNSharedElementGeometry.ContentMode.CENTER_INSIDE);

    for (int index = 0; index < 10_000; index++) {
      float progress = index / 9_999.0f;
      RNSharedElementGeometry.evaluateInto(
              frame,
              start,
              end,
              startSpec,
              endSpec,
              progress,
              RNSharedElementResize.values()[index % RNSharedElementResize.values().length],
              RNSharedElementAlign.values()[index % RNSharedElementAlign.values().length]);

      assertSame(container, frame.container);
      assertSame(startContent, frame.startContent);
      assertSame(endContent, frame.endContent);
      assertSame(scratchStart, frame.scratchStart);
      assertSame(scratchEnd, frame.scratchEnd);
    }
  }
}
