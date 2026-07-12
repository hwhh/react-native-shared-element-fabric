#include <assert.h>
#include <math.h>

#include "../../ios/RNSharedElementSnapshotGeometry.h"

static int RNSharedElementNearlyEqual(CGFloat left, CGFloat right)
{
  return fabs(left - right) < 0.000001;
}

static void RNSharedElementAssertPoint(CGPoint point, CGFloat x, CGFloat y)
{
  assert(RNSharedElementNearlyEqual(point.x, x));
  assert(RNSharedElementNearlyEqual(point.y, y));
}

int main(void)
{
  CGRect bounds = CGRectMake(0, 0, 100, 50);
  CGPoint anchorPoint = CGPointMake(0.5, 0.5);
  CGPoint position = CGPointMake(80, 45);
  CGAffineTransform transform = RNSharedElementLayerToParentTransform(
    bounds,
    position,
    anchorPoint,
    CGAffineTransformIdentity
  );
  RNSharedElementAssertPoint(
    CGPointApplyAffineTransform(CGPointMake(50, 25), transform),
    80,
    45
  );
  RNSharedElementAssertPoint(
    CGPointApplyAffineTransform(CGPointMake(0, 0), transform),
    30,
    20
  );

  bounds = CGRectMake(10, 20, 40, 60);
  anchorPoint = CGPointMake(0.25, 0.75);
  position = CGPointMake(100, 200);
  transform = RNSharedElementLayerToParentTransform(
    bounds,
    position,
    anchorPoint,
    CGAffineTransformMakeRotation((CGFloat)M_PI_2)
  );
  CGPoint localAnchor = CGPointMake(20, 65);
  RNSharedElementAssertPoint(
    CGPointApplyAffineTransform(localAnchor, transform),
    100,
    200
  );
  RNSharedElementAssertPoint(
    CGPointApplyAffineTransform(CGPointMake(30, 65), transform),
    100,
    210
  );

  bounds = CGRectMake(0, 0, 20, 10);
  anchorPoint = CGPointMake(0.5, 0.5);
  position = CGPointMake(40, 30);
  transform = RNSharedElementLayerToParentTransform(
    bounds,
    position,
    anchorPoint,
    CGAffineTransformMakeTranslation(7, -3)
  );
  RNSharedElementAssertPoint(
    CGPointApplyAffineTransform(CGPointMake(10, 5), transform),
    47,
    27
  );

  return 0;
}
