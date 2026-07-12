#ifndef RNSharedElementSnapshotGeometry_h
#define RNSharedElementSnapshotGeometry_h

#include <CoreGraphics/CoreGraphics.h>

/** Maps a child layer's local coordinates into its parent layer. */
static inline CGAffineTransform RNSharedElementLayerToParentTransform(
  CGRect bounds,
  CGPoint position,
  CGPoint anchorPoint,
  CGAffineTransform transform)
{
  CGPoint anchor = CGPointMake(
    bounds.origin.x + bounds.size.width * anchorPoint.x,
    bounds.origin.y + bounds.size.height * anchorPoint.y
  );
  CGAffineTransform result = transform;
  result.tx += position.x - (transform.a * anchor.x + transform.c * anchor.y);
  result.ty += position.y - (transform.b * anchor.x + transform.d * anchor.y);
  return result;
}

#endif
