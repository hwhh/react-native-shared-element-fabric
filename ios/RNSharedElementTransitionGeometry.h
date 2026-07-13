//
//  RNSharedElementTransitionGeometry.h
//  react-native-shared-element
//

#ifndef RNSharedElementTransitionGeometry_h
#define RNSharedElementTransitionGeometry_h

#include <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdbool.h>

// These values deliberately mirror RNSharedElementTypes.h. Keeping this
// evaluator free of UIKit/Foundation makes the frame policy directly testable
// with the host toolchain; RNSharedElementTransition.m asserts the mapping.
typedef enum RNSharedElementGeometryResize {
  RNSharedElementGeometryResizeAuto = 0,
  RNSharedElementGeometryResizeStretch = 1,
  RNSharedElementGeometryResizeClip = 2,
  RNSharedElementGeometryResizeNone = 3
} RNSharedElementGeometryResize;

typedef enum RNSharedElementGeometryAlign {
  RNSharedElementGeometryAlignAuto = 0,
  RNSharedElementGeometryAlignLeftTop = 1,
  RNSharedElementGeometryAlignLeftCenter = 2,
  RNSharedElementGeometryAlignLeftBottom = 3,
  RNSharedElementGeometryAlignRightTop = 4,
  RNSharedElementGeometryAlignRightCenter = 5,
  RNSharedElementGeometryAlignRightBottom = 6,
  RNSharedElementGeometryAlignCenterTop = 7,
  RNSharedElementGeometryAlignCenterCenter = 8,
  RNSharedElementGeometryAlignCenterBottom = 9
} RNSharedElementGeometryAlign;

// Natural size of one immutable content plane in each endpoint container.
// UIKit content-mode and inset handling are resolved once by the caller; the
// per-frame evaluator below then applies public resize/alignment semantics in a
// single path for MOVE, FADE, FADE_IN and FADE_OUT.
typedef struct RNSharedElementGeometryContentEndpoints {
  CGSize startSize;
  CGSize endSize;
} RNSharedElementGeometryContentEndpoints;

typedef struct RNSharedElementGeometryFrame {
  CGRect container;
  // Content frames are local to `container`, ready for renderer subviews.
  CGRect startContent;
  CGRect endContent;
  bool clipsContent;
} RNSharedElementGeometryFrame;

static inline CGFloat RNSharedElementGeometryFiniteOrZero(CGFloat value)
{
  return isfinite((double)value) ? value : 0.0;
}

static inline CGFloat RNSharedElementGeometryPositiveOrZero(CGFloat value)
{
  return isfinite((double)value) && value > 0.0 ? value : 0.0;
}

static inline CGFloat RNSharedElementGeometryLerp(
  CGFloat start,
  CGFloat end,
  CGFloat position)
{
  CGFloat value = start + ((end - start) * position);
  return RNSharedElementGeometryFiniteOrZero(value);
}

static inline CGFloat RNSharedElementGeometryUnitPosition(CGFloat position)
{
  if (!isfinite((double)position) || position <= 0.0) return 0.0;
  if (position >= 1.0) return 1.0;
  return position;
}

static inline CGRect RNSharedElementGeometrySanitizeRect(CGRect rect)
{
  return CGRectMake(
    RNSharedElementGeometryFiniteOrZero(rect.origin.x),
    RNSharedElementGeometryFiniteOrZero(rect.origin.y),
    RNSharedElementGeometryPositiveOrZero(rect.size.width),
    RNSharedElementGeometryPositiveOrZero(rect.size.height)
  );
}

static inline CGSize RNSharedElementGeometrySanitizeSize(CGSize size)
{
  return CGSizeMake(
    RNSharedElementGeometryPositiveOrZero(size.width),
    RNSharedElementGeometryPositiveOrZero(size.height)
  );
}

static inline CGPoint RNSharedElementGeometryAlignmentFactors(
  RNSharedElementGeometryAlign align)
{
  switch (align) {
    case RNSharedElementGeometryAlignLeftTop:
      return CGPointMake(0.0, 0.0);
    case RNSharedElementGeometryAlignLeftCenter:
      return CGPointMake(0.0, 0.5);
    case RNSharedElementGeometryAlignLeftBottom:
      return CGPointMake(0.0, 1.0);
    case RNSharedElementGeometryAlignRightTop:
      return CGPointMake(1.0, 0.0);
    case RNSharedElementGeometryAlignRightCenter:
      return CGPointMake(1.0, 0.5);
    case RNSharedElementGeometryAlignRightBottom:
      return CGPointMake(1.0, 1.0);
    case RNSharedElementGeometryAlignCenterTop:
      return CGPointMake(0.5, 0.0);
    case RNSharedElementGeometryAlignCenterBottom:
      return CGPointMake(0.5, 1.0);
    case RNSharedElementGeometryAlignAuto:
    case RNSharedElementGeometryAlignCenterCenter:
    default:
      return CGPointMake(0.5, 0.5);
  }
}

static inline CGRect RNSharedElementGeometryAlignSize(
  CGSize containerSize,
  CGSize requestedSize,
  RNSharedElementGeometryAlign align)
{
  CGSize container = RNSharedElementGeometrySanitizeSize(containerSize);
  CGSize content = RNSharedElementGeometrySanitizeSize(requestedSize);
  CGPoint factors = RNSharedElementGeometryAlignmentFactors(align);
  return CGRectMake(
    (container.width - content.width) * factors.x,
    (container.height - content.height) * factors.y,
    content.width,
    content.height
  );
}

static inline CGSize RNSharedElementGeometryContentSize(
  CGSize containerSize,
  RNSharedElementGeometryContentEndpoints endpoints,
  CGFloat position,
  RNSharedElementGeometryResize resize,
  bool isStartPlane)
{
  CGSize startSize = RNSharedElementGeometrySanitizeSize(endpoints.startSize);
  CGSize endSize = RNSharedElementGeometrySanitizeSize(endpoints.endSize);
  switch (resize) {
    case RNSharedElementGeometryResizeStretch:
      return RNSharedElementGeometrySanitizeSize(containerSize);
    case RNSharedElementGeometryResizeClip:
    case RNSharedElementGeometryResizeNone:
      return isStartPlane ? startSize : endSize;
    case RNSharedElementGeometryResizeAuto:
    default:
      return CGSizeMake(
        RNSharedElementGeometryLerp(startSize.width, endSize.width, position),
        RNSharedElementGeometryLerp(startSize.height, endSize.height, position)
      );
  }
}

static inline RNSharedElementGeometryFrame RNSharedElementGeometryEvaluate(
  CGRect startContainer,
  CGRect endContainer,
  RNSharedElementGeometryContentEndpoints startContent,
  RNSharedElementGeometryContentEndpoints endContent,
  CGFloat position,
  RNSharedElementGeometryResize resize,
  RNSharedElementGeometryAlign align)
{
  CGRect start = RNSharedElementGeometrySanitizeRect(startContainer);
  CGRect end = RNSharedElementGeometrySanitizeRect(endContainer);
  CGFloat unitPosition = RNSharedElementGeometryUnitPosition(position);
  RNSharedElementGeometryFrame frame;
  frame.container = CGRectMake(
    RNSharedElementGeometryLerp(start.origin.x, end.origin.x, unitPosition),
    RNSharedElementGeometryLerp(start.origin.y, end.origin.y, unitPosition),
    RNSharedElementGeometryLerp(start.size.width, end.size.width, unitPosition),
    RNSharedElementGeometryLerp(start.size.height, end.size.height, unitPosition)
  );
  frame.startContent = RNSharedElementGeometryAlignSize(
    frame.container.size,
    RNSharedElementGeometryContentSize(
      frame.container.size,
      startContent,
      unitPosition,
      resize,
      true
    ),
    align
  );
  frame.endContent = RNSharedElementGeometryAlignSize(
    frame.container.size,
    RNSharedElementGeometryContentSize(
      frame.container.size,
      endContent,
      unitPosition,
      resize,
      false
    ),
    align
  );
  frame.clipsContent = resize != RNSharedElementGeometryResizeNone;
  return frame;
}

static inline bool RNSharedElementGeometryRectsHaveSameCoverage(
  CGRect first,
  CGRect second,
  CGFloat epsilon)
{
  CGFloat tolerance = RNSharedElementGeometryPositiveOrZero(epsilon);
  CGRect a = RNSharedElementGeometrySanitizeRect(first);
  CGRect b = RNSharedElementGeometrySanitizeRect(second);
  return fabs((double)(a.origin.x - b.origin.x)) <= tolerance &&
    fabs((double)(a.origin.y - b.origin.y)) <= tolerance &&
    fabs((double)(CGRectGetMaxX(a) - CGRectGetMaxX(b))) <= tolerance &&
    fabs((double)(CGRectGetMaxY(a) - CGRectGetMaxY(b))) <= tolerance;
}

static inline bool RNSharedElementGeometryCanKeepBottomOpaque(
  RNSharedElementGeometryResize resize,
  bool startOpaque,
  bool endOpaque,
  CGRect startFrame,
  CGRect endFrame)
{
  bool converging = resize == RNSharedElementGeometryResizeAuto ||
    resize == RNSharedElementGeometryResizeStretch;
  return converging && startOpaque && endOpaque &&
    RNSharedElementGeometryRectsHaveSameCoverage(startFrame, endFrame, 0.5);
}

#endif
