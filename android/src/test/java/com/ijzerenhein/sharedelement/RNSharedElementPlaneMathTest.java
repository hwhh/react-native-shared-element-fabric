package com.ijzerenhein.sharedelement;

import static org.junit.Assert.assertEquals;

import org.junit.Test;

public class RNSharedElementPlaneMathTest {
  private static final float EPSILON = 0.0001f;

  @Test
  public void opaqueConvergingFadeMaintainsFullCoverage() {
    float start = RNSharedElementPlaneMath.startContentOpacity(
        RNSharedElementAnimation.FADE,
        RNSharedElementResize.AUTO,
        0.5f,
        true,
        true,
        true);
    float end = RNSharedElementPlaneMath.endContentOpacity(
        RNSharedElementAnimation.FADE,
        0.5f);
    float sourceOverCoverage = 1.0f - ((1.0f - start) * (1.0f - end));

    assertEquals(1.0f, sourceOverCoverage, EPSILON);
  }

  @Test
  public void transparentFadeFullyRemovesSourceAtDestination() {
    float midpoint = RNSharedElementPlaneMath.startContentOpacity(
        RNSharedElementAnimation.FADE,
        RNSharedElementResize.AUTO,
        0.5f,
        false,
        true,
        true);
    float destination = RNSharedElementPlaneMath.startContentOpacity(
        RNSharedElementAnimation.FADE,
        RNSharedElementResize.AUTO,
        1.0f,
        false,
        true,
        true);

    assertEquals(0.5f, midpoint, EPSILON);
    assertEquals(0.0f, destination, EPSILON);
  }

  @Test
  public void mismatchedBoundsNeverKeepTheBottomOpaque() {
    assertEquals(0.5f, RNSharedElementPlaneMath.startContentOpacity(
        RNSharedElementAnimation.FADE,
        RNSharedElementResize.AUTO,
        0.5f,
        true,
        true,
        false), EPSILON);
  }

  @Test
  public void chromeIsOwnedByExactlyOnePlane() {
    assertEquals(1.0f, RNSharedElementPlaneMath.chromeOpacity(
        RNSharedElementAnimation.FADE, 0.5f, false, false, false), EPSILON);
    assertEquals(0.5f, RNSharedElementPlaneMath.chromeOpacity(
        RNSharedElementAnimation.FADE, 0.5f, true, false, false), EPSILON);
    assertEquals(0.0f, RNSharedElementPlaneMath.chromeOpacity(
        RNSharedElementAnimation.FADE, 0.5f, true, true, false), EPSILON);
    assertEquals(0.0f, RNSharedElementPlaneMath.chromeOpacity(
        RNSharedElementAnimation.MOVE, 0.5f, false, true, true), EPSILON);
  }

  @Test
  public void detachedShadowFadesAtOneSidedEndpoints() {
    assertEquals(0.0f, RNSharedElementPlaneMath.shadowOpacity(
        RNSharedElementAnimation.FADE_IN, 0.0f), EPSILON);
    assertEquals(0.0f, RNSharedElementPlaneMath.shadowOpacity(
        RNSharedElementAnimation.FADE_OUT, 1.0f), EPSILON);
  }
}
