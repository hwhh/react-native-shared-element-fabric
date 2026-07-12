package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class RNSharedElementGeometryTest {
  private static final float EPSILON = 0.0001f;

  @Test
  public void interpolatesContainerAndGenericAutoContentAcrossTheWholeFlight() {
    RNSharedElementFrameState.Rect start = rect(10.0f, 20.0f, 100.0f, 50.0f);
    RNSharedElementFrameState.Rect end = rect(30.0f, 40.0f, 200.0f, 100.0f);
    RNSharedElementGeometry.ContentSpec generic = genericSpec();
    float[] progressValues = {0.0f, 0.25f, 0.5f, 0.75f, 1.0f};

    for (float progress : progressValues) {
      RNSharedElementFrameState frame = evaluate(
              start,
              end,
              generic,
              generic,
              progress,
              RNSharedElementResize.AUTO,
              RNSharedElementAlign.AUTO);
      float expectedLeft = 10.0f + (20.0f * progress);
      float expectedTop = 20.0f + (20.0f * progress);
      float expectedWidth = 100.0f + (100.0f * progress);
      float expectedHeight = 50.0f + (50.0f * progress);
      assertRect(frame.container, expectedLeft, expectedTop, expectedWidth, expectedHeight);
      assertRect(frame.startContent, expectedLeft, expectedTop, expectedWidth, expectedHeight);
      assertRect(frame.endContent, expectedLeft, expectedTop, expectedWidth, expectedHeight);
      assertTrue(frame.clipsContent);
    }
  }

  @Test
  public void computesEveryContentModeWithoutAndroidRuntimeTypes() {
    RNSharedElementFrameState.Rect container = rect(0.0f, 0.0f, 100.0f, 100.0f);
    RNSharedElementGeometry.ContentSpec largeImage = imageSpec(400.0f, 200.0f);
    RNSharedElementFrameState.Rect output = new RNSharedElementFrameState.Rect();

    RNSharedElementGeometry.layoutContentInto(
            output, container, largeImage, RNSharedElementGeometry.ContentMode.STRETCH);
    assertRect(output, 0.0f, 0.0f, 100.0f, 100.0f);

    RNSharedElementGeometry.layoutContentInto(
            output, container, largeImage, RNSharedElementGeometry.ContentMode.CONTAIN);
    assertRect(output, 0.0f, 25.0f, 100.0f, 50.0f);

    RNSharedElementGeometry.layoutContentInto(
            output, container, largeImage, RNSharedElementGeometry.ContentMode.COVER);
    assertRect(output, -50.0f, 0.0f, 200.0f, 100.0f);

    RNSharedElementGeometry.layoutContentInto(
            output, container, largeImage, RNSharedElementGeometry.ContentMode.CENTER_INSIDE);
    assertRect(output, 0.0f, 25.0f, 100.0f, 50.0f);

    RNSharedElementGeometry.ContentSpec smallImage = imageSpec(40.0f, 20.0f);
    RNSharedElementGeometry.layoutContentInto(
            output, container, smallImage, RNSharedElementGeometry.ContentMode.CENTER_INSIDE);
    assertRect(output, 30.0f, 40.0f, 40.0f, 20.0f);
  }

  @Test
  public void autoInterpolatesBetweenEndpointImageModes() {
    RNSharedElementFrameState.Rect start = rect(0.0f, 0.0f, 100.0f, 100.0f);
    RNSharedElementFrameState.Rect end = rect(0.0f, 0.0f, 200.0f, 100.0f);
    RNSharedElementGeometry.ContentSpec image = new RNSharedElementGeometry.ContentSpec().set(
            400.0f,
            200.0f,
            RNSharedElementGeometry.ContentMode.CONTAIN,
            RNSharedElementGeometry.ContentMode.COVER);

    RNSharedElementFrameState frame = evaluate(
            start,
            end,
            image,
            image,
            0.5f,
            RNSharedElementResize.AUTO,
            RNSharedElementAlign.AUTO);

    assertRect(frame.container, 0.0f, 0.0f, 150.0f, 100.0f);
    assertRect(frame.startContent, 0.0f, 12.5f, 150.0f, 75.0f);
    assertRect(frame.endContent, 0.0f, 12.5f, 150.0f, 75.0f);
  }

  @Test
  public void stretchOverridesImageAspectGeometry() {
    RNSharedElementFrameState.Rect start = rect(5.0f, 10.0f, 100.0f, 100.0f);
    RNSharedElementFrameState.Rect end = rect(25.0f, 30.0f, 200.0f, 80.0f);
    RNSharedElementGeometry.ContentSpec image = new RNSharedElementGeometry.ContentSpec().set(
            400.0f,
            200.0f,
            RNSharedElementGeometry.ContentMode.CONTAIN,
            RNSharedElementGeometry.ContentMode.COVER);

    RNSharedElementFrameState frame = evaluate(
            start,
            end,
            image,
            image,
            0.5f,
            RNSharedElementResize.STRETCH,
            RNSharedElementAlign.LEFT_TOP);

    assertRect(frame.container, 15.0f, 20.0f, 150.0f, 90.0f);
    assertRect(frame.startContent, 15.0f, 20.0f, 150.0f, 90.0f);
    assertRect(frame.endContent, 15.0f, 20.0f, 150.0f, 90.0f);
  }

  @Test
  public void clipAndNoneRetainEachLayersEndpointSize() {
    RNSharedElementFrameState.Rect start = rect(0.0f, 0.0f, 100.0f, 50.0f);
    RNSharedElementFrameState.Rect end = rect(0.0f, 0.0f, 200.0f, 100.0f);
    RNSharedElementGeometry.ContentSpec generic = genericSpec();

    RNSharedElementFrameState clip = evaluate(
            start,
            end,
            generic,
            generic,
            0.5f,
            RNSharedElementResize.CLIP,
            RNSharedElementAlign.AUTO);
    assertRect(clip.container, 0.0f, 0.0f, 150.0f, 75.0f);
    assertRect(clip.startContent, 25.0f, 12.5f, 100.0f, 50.0f);
    assertRect(clip.endContent, -25.0f, -12.5f, 200.0f, 100.0f);
    assertTrue(clip.clipsContent);

    RNSharedElementFrameState none = evaluate(
            start,
            end,
            generic,
            generic,
            0.5f,
            RNSharedElementResize.NONE,
            RNSharedElementAlign.AUTO);
    assertRect(none.startContent, 25.0f, 12.5f, 100.0f, 50.0f);
    assertRect(none.endContent, -25.0f, -12.5f, 200.0f, 100.0f);
    assertFalse(none.clipsContent);
  }

  @Test
  public void supportsAllNineAlignmentsAndAuto() {
    RNSharedElementFrameState.Rect container = rect(10.0f, 20.0f, 200.0f, 100.0f);
    RNSharedElementGeometry.ContentSpec content = new RNSharedElementGeometry.ContentSpec().set(
            50.0f,
            20.0f,
            RNSharedElementGeometry.ContentMode.CENTER_INSIDE,
            RNSharedElementGeometry.ContentMode.CENTER_INSIDE);

    assertAligned(container, content, RNSharedElementAlign.LEFT_TOP, 10.0f, 20.0f);
    assertAligned(container, content, RNSharedElementAlign.LEFT_CENTER, 10.0f, 60.0f);
    assertAligned(container, content, RNSharedElementAlign.LEFT_BOTTOM, 10.0f, 100.0f);
    assertAligned(container, content, RNSharedElementAlign.RIGHT_TOP, 160.0f, 20.0f);
    assertAligned(container, content, RNSharedElementAlign.RIGHT_CENTER, 160.0f, 60.0f);
    assertAligned(container, content, RNSharedElementAlign.RIGHT_BOTTOM, 160.0f, 100.0f);
    assertAligned(container, content, RNSharedElementAlign.CENTER_TOP, 85.0f, 20.0f);
    assertAligned(container, content, RNSharedElementAlign.CENTER_CENTER, 85.0f, 60.0f);
    assertAligned(container, content, RNSharedElementAlign.CENTER_BOTTOM, 85.0f, 100.0f);
    assertAligned(container, content, RNSharedElementAlign.AUTO, 85.0f, 60.0f);
  }

  @Test
  public void reversedFlightProducesTheSameFrameAtMirroredProgress() {
    RNSharedElementFrameState.Rect start = rect(-20.0f, 10.0f, 80.0f, 120.0f);
    RNSharedElementFrameState.Rect end = rect(140.0f, 60.0f, 240.0f, 90.0f);
    RNSharedElementGeometry.ContentSpec forwardSpec = new RNSharedElementGeometry.ContentSpec().set(
            300.0f,
            200.0f,
            RNSharedElementGeometry.ContentMode.CONTAIN,
            RNSharedElementGeometry.ContentMode.COVER);
    RNSharedElementGeometry.ContentSpec reverseSpec = new RNSharedElementGeometry.ContentSpec().set(
            300.0f,
            200.0f,
            RNSharedElementGeometry.ContentMode.COVER,
            RNSharedElementGeometry.ContentMode.CONTAIN);

    RNSharedElementFrameState forward = evaluate(
            start,
            end,
            forwardSpec,
            forwardSpec,
            0.3f,
            RNSharedElementResize.AUTO,
            RNSharedElementAlign.RIGHT_BOTTOM);
    RNSharedElementFrameState reverse = evaluate(
            end,
            start,
            reverseSpec,
            reverseSpec,
            0.7f,
            RNSharedElementResize.AUTO,
            RNSharedElementAlign.RIGHT_BOTTOM);

    assertRectEquals(forward.container, reverse.container);
    assertRectEquals(forward.startContent, reverse.startContent);
    assertRectEquals(forward.endContent, reverse.endContent);
  }

  @Test
  public void invalidInputsCannotProduceNaNInfinityOrNegativeOutputSizes() {
    RNSharedElementFrameState.Rect invalidStart = new RNSharedElementFrameState.Rect();
    invalidStart.left = Float.NaN;
    invalidStart.top = Float.NEGATIVE_INFINITY;
    invalidStart.right = -10.0f;
    invalidStart.bottom = -20.0f;
    RNSharedElementFrameState.Rect invalidEnd = new RNSharedElementFrameState.Rect();
    invalidEnd.left = 20.0f;
    invalidEnd.top = 30.0f;
    invalidEnd.right = Float.POSITIVE_INFINITY;
    invalidEnd.bottom = Float.NaN;
    RNSharedElementGeometry.ContentSpec invalidContent = new RNSharedElementGeometry.ContentSpec().set(
            Float.NaN,
            -100.0f,
            null,
            null);

    RNSharedElementFrameState frame = evaluate(
            invalidStart,
            invalidEnd,
            invalidContent,
            invalidContent,
            Float.NaN,
            RNSharedElementResize.AUTO,
            RNSharedElementAlign.AUTO);

    assertValidRect(frame.container);
    assertValidRect(frame.startContent);
    assertValidRect(frame.endContent);
  }

  private static void assertAligned(
          RNSharedElementFrameState.Rect container,
          RNSharedElementGeometry.ContentSpec content,
          RNSharedElementAlign align,
          float expectedLeft,
          float expectedTop) {
    RNSharedElementFrameState frame = evaluate(
            container,
            container,
            content,
            content,
            0.5f,
            RNSharedElementResize.CLIP,
            align);
    assertRect(frame.startContent, expectedLeft, expectedTop, 50.0f, 20.0f);
    assertRect(frame.endContent, expectedLeft, expectedTop, 50.0f, 20.0f);
  }

  private static RNSharedElementFrameState evaluate(
          RNSharedElementFrameState.Rect start,
          RNSharedElementFrameState.Rect end,
          RNSharedElementGeometry.ContentSpec startContent,
          RNSharedElementGeometry.ContentSpec endContent,
          float progress,
          RNSharedElementResize resize,
          RNSharedElementAlign align) {
    RNSharedElementFrameState frame = new RNSharedElementFrameState();
    RNSharedElementGeometry.evaluateInto(
            frame, start, end, startContent, endContent, progress, resize, align);
    return frame;
  }

  private static RNSharedElementFrameState.Rect rect(
          float left,
          float top,
          float width,
          float height) {
    return new RNSharedElementFrameState.Rect().set(left, top, left + width, top + height);
  }

  private static RNSharedElementGeometry.ContentSpec genericSpec() {
    return new RNSharedElementGeometry.ContentSpec().set(
            0.0f,
            0.0f,
            RNSharedElementGeometry.ContentMode.STRETCH,
            RNSharedElementGeometry.ContentMode.STRETCH);
  }

  private static RNSharedElementGeometry.ContentSpec imageSpec(float width, float height) {
    return new RNSharedElementGeometry.ContentSpec().set(
            width,
            height,
            RNSharedElementGeometry.ContentMode.STRETCH,
            RNSharedElementGeometry.ContentMode.STRETCH);
  }

  private static void assertRect(
          RNSharedElementFrameState.Rect actual,
          float left,
          float top,
          float width,
          float height) {
    assertEquals(left, actual.left, EPSILON);
    assertEquals(top, actual.top, EPSILON);
    assertEquals(width, actual.width(), EPSILON);
    assertEquals(height, actual.height(), EPSILON);
  }

  private static void assertRectEquals(
          RNSharedElementFrameState.Rect expected,
          RNSharedElementFrameState.Rect actual) {
    assertRect(actual, expected.left, expected.top, expected.width(), expected.height());
  }

  private static void assertValidRect(RNSharedElementFrameState.Rect rect) {
    assertTrue(Float.isFinite(rect.left));
    assertTrue(Float.isFinite(rect.top));
    assertTrue(Float.isFinite(rect.right));
    assertTrue(Float.isFinite(rect.bottom));
    assertTrue(rect.width() >= 0.0f);
    assertTrue(rect.height() >= 0.0f);
  }
}
