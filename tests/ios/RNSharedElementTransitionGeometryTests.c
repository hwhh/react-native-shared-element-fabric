#include <assert.h>
#include <math.h>

#include "../../ios/RNSharedElementTransitionGeometry.h"

#define EPSILON 0.0001

static void assert_close(CGFloat actual, CGFloat expected)
{
  assert(fabs((double)(actual - expected)) <= EPSILON);
}

static void assert_rect(
  CGRect actual,
  CGFloat x,
  CGFloat y,
  CGFloat width,
  CGFloat height)
{
  assert_close(actual.origin.x, x);
  assert_close(actual.origin.y, y);
  assert_close(actual.size.width, width);
  assert_close(actual.size.height, height);
}

static RNSharedElementGeometryContentEndpoints endpoints(
  CGFloat startWidth,
  CGFloat startHeight,
  CGFloat endWidth,
  CGFloat endHeight)
{
  RNSharedElementGeometryContentEndpoints value = {
    .startSize = { startWidth, startHeight },
    .endSize = { endWidth, endHeight }
  };
  return value;
}

static RNSharedElementGeometryFrame evaluate(
  RNSharedElementGeometryResize resize,
  RNSharedElementGeometryAlign align)
{
  return RNSharedElementGeometryEvaluate(
    CGRectMake(10.0, 20.0, 100.0, 50.0),
    CGRectMake(30.0, 40.0, 200.0, 100.0),
    endpoints(80.0, 40.0, 160.0, 80.0),
    endpoints(50.0, 25.0, 120.0, 60.0),
    0.5,
    resize,
    align
  );
}

static void test_resize_modes(void)
{
  RNSharedElementGeometryFrame autoFrame = evaluate(
    RNSharedElementGeometryResizeAuto,
    RNSharedElementGeometryAlignAuto
  );
  assert_rect(autoFrame.container, 20.0, 30.0, 150.0, 75.0);
  assert_rect(autoFrame.startContent, 15.0, 7.5, 120.0, 60.0);
  assert_rect(autoFrame.endContent, 32.5, 16.25, 85.0, 42.5);
  assert(autoFrame.clipsContent);

  RNSharedElementGeometryFrame stretchFrame = evaluate(
    RNSharedElementGeometryResizeStretch,
    RNSharedElementGeometryAlignLeftTop
  );
  assert_rect(stretchFrame.startContent, 0.0, 0.0, 150.0, 75.0);
  assert_rect(stretchFrame.endContent, 0.0, 0.0, 150.0, 75.0);

  RNSharedElementGeometryFrame clipFrame = evaluate(
    RNSharedElementGeometryResizeClip,
    RNSharedElementGeometryAlignRightBottom
  );
  assert_rect(clipFrame.startContent, 70.0, 35.0, 80.0, 40.0);
  assert_rect(clipFrame.endContent, 30.0, 15.0, 120.0, 60.0);
  assert(clipFrame.clipsContent);

  RNSharedElementGeometryFrame noneFrame = evaluate(
    RNSharedElementGeometryResizeNone,
    RNSharedElementGeometryAlignRightBottom
  );
  assert_rect(noneFrame.startContent, 70.0, 35.0, 80.0, 40.0);
  assert_rect(noneFrame.endContent, 30.0, 15.0, 120.0, 60.0);
  assert(!noneFrame.clipsContent);
}

static void test_all_alignments(void)
{
  struct AlignmentExpectation {
    RNSharedElementGeometryAlign align;
    CGFloat x;
    CGFloat y;
  } expectations[] = {
    { RNSharedElementGeometryAlignAuto, 50.0, 27.5 },
    { RNSharedElementGeometryAlignLeftTop, 0.0, 0.0 },
    { RNSharedElementGeometryAlignLeftCenter, 0.0, 27.5 },
    { RNSharedElementGeometryAlignLeftBottom, 0.0, 55.0 },
    { RNSharedElementGeometryAlignRightTop, 100.0, 0.0 },
    { RNSharedElementGeometryAlignRightCenter, 100.0, 27.5 },
    { RNSharedElementGeometryAlignRightBottom, 100.0, 55.0 },
    { RNSharedElementGeometryAlignCenterTop, 50.0, 0.0 },
    { RNSharedElementGeometryAlignCenterCenter, 50.0, 27.5 },
    { RNSharedElementGeometryAlignCenterBottom, 50.0, 55.0 }
  };

  for (size_t index = 0; index < sizeof(expectations) / sizeof(expectations[0]); index++) {
    CGRect frame = RNSharedElementGeometryAlignSize(
      CGSizeMake(150.0, 75.0),
      CGSizeMake(50.0, 20.0),
      expectations[index].align
    );
    assert_rect(frame, expectations[index].x, expectations[index].y, 50.0, 20.0);
  }
}

static void test_opaque_coverage_policy(void)
{
  CGRect full = CGRectMake(0.0, 0.0, 100.0, 50.0);
  CGRect withinPixelTolerance = CGRectMake(0.25, -0.25, 100.0, 50.0);
  CGRect differentAspect = CGRectMake(0.0, 12.5, 100.0, 25.0);

  assert(RNSharedElementGeometryCanKeepBottomOpaque(
    RNSharedElementGeometryResizeAuto,
    true,
    true,
    full,
    withinPixelTolerance
  ));
  assert(!RNSharedElementGeometryCanKeepBottomOpaque(
    RNSharedElementGeometryResizeAuto,
    true,
    true,
    full,
    differentAspect
  ));
  assert(!RNSharedElementGeometryCanKeepBottomOpaque(
    RNSharedElementGeometryResizeClip,
    true,
    true,
    full,
    full
  ));
  assert(!RNSharedElementGeometryCanKeepBottomOpaque(
    RNSharedElementGeometryResizeStretch,
    false,
    true,
    full,
    full
  ));
}

static void test_invalid_inputs_are_bounded(void)
{
  RNSharedElementGeometryFrame frame = RNSharedElementGeometryEvaluate(
    CGRectMake(NAN, -INFINITY, -100.0, NAN),
    CGRectMake(20.0, 30.0, INFINITY, -50.0),
    endpoints(NAN, -10.0, INFINITY, 20.0),
    endpoints(10.0, 10.0, 20.0, 20.0),
    NAN,
    RNSharedElementGeometryResizeAuto,
    RNSharedElementGeometryAlignAuto
  );

  assert(isfinite((double)frame.container.origin.x));
  assert(isfinite((double)frame.container.origin.y));
  assert(frame.container.size.width >= 0.0);
  assert(frame.container.size.height >= 0.0);
  assert(frame.startContent.size.width >= 0.0);
  assert(frame.startContent.size.height >= 0.0);
}

int main(void)
{
  test_resize_modes();
  test_all_alignments();
  test_opaque_coverage_policy();
  test_invalid_inputs_are_bounded();
  return 0;
}
