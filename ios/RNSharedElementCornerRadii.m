//
//  RNSharedElementCornerRadii_m
//  react-native-shared-element
//

#import "RNSharedElementCornerRadii.h"
#import <React/RCTUtils.h>
#import <React/RCTI18nUtil.h>

static CGFloat RNSharedElementDefaultIfNegativeTo(CGFloat defaultValue, CGFloat x)
{
  return x >= 0 ? x : defaultValue;
};

#define RADII_COUNT 9

static NSArray<NSNumber *> *RNSharedElementDottedPattern;
static NSArray<NSNumber *> *RNSharedElementDashedPattern;

@implementation RNSharedElementCornerRadii {
  CGFloat _radii[RADII_COUNT];
  BOOL _invalidated;
  CGRect _cachedBounds;
  RCTCornerRadii _cachedRadii;
}

+ (void)initialize
{
  if (self != [RNSharedElementCornerRadii class]) return;
  // Dash arrays are immutable renderer constants. The progress path only
  // switches references; it never allocates NSNumber/NSArray instances.
  RNSharedElementDottedPattern = @[@0, @2];
  RNSharedElementDashedPattern = @[@3, @3];
}

- (instancetype)init
{
  if (self = [super init]) {
    _invalidated = YES;
    _layoutDirection = UIUserInterfaceLayoutDirectionLeftToRight;
    for (int i = 0; i < RADII_COUNT; i++) {
      _radii[i] = -1;
    }
  }
  return self;
}


#pragma mark Properties

- (void)setLayoutDirection:(UIUserInterfaceLayoutDirection)layoutDirection
{
  if (_layoutDirection != layoutDirection) {
    _layoutDirection = layoutDirection;
    _invalidated = YES;
  }
}


#pragma mark Methods

- (CGFloat)radiusForCorner:(RNSharedElementCorner)corner
{
  return _radii[corner];
}

- (BOOL)setRadius:(CGFloat)radius corner:(RNSharedElementCorner)corner
{
  if (_radii[corner] != radius) {
    _radii[corner] = radius;
    _invalidated = YES;
    return YES;
  }
  return NO;
}

- (void)updateClipMaskForLayer:(CALayer *)layer
                        bounds:(CGRect)bounds
                    shapeLayer:(CAShapeLayer *)shapeLayer
{
  RCTCornerRadii radii = [self radiiForBounds:bounds];
  
  CALayer *mask = nil;
  CGFloat cornerRadius = 0;
  
  if (RCTCornerRadiiAreEqualAndSymmetrical(radii)) {
    cornerRadius = radii.topLeftHorizontal;
    if (shapeLayer.path != nil) shapeLayer.path = nil;
  } else {
    // Asymmetric per-corner radii require a CAShapeLayer mask. But a mask has
    // alpha 0 everywhere outside its path, which clips away any drop shadow the
    // layer casts (the same reason masksToBounds kills shadows). The outer
    // style view is deliberately left unmasked so its shadow can render outside
    // the rounded rect; assigning this mask there would defeat that. When the
    // layer carries a visible shadow, fall back to a symmetric cornerRadius so
    // the shadow survives. Content clipping for asymmetric radii is still done
    // by the inner clip view, which has no shadow and keeps its precise mask.
    BOOL hasShadow = layer.shadowOpacity * CGColorGetAlpha(layer.shadowColor) > 0;
    if (hasShadow) {
      cornerRadius = radii.topLeftHorizontal;
      if (shapeLayer.path != nil) shapeLayer.path = nil;
    } else {
      RCTCornerInsets cornerInsets = RCTGetCornerInsets(radii, UIEdgeInsetsZero);
      CGPathRef path = RCTPathCreateWithRoundedRect(bounds, cornerInsets, NULL, NO);
      shapeLayer.path = path;
      CGPathRelease(path);
      mask = shapeLayer;
    }
  }
  
  if (layer.cornerRadius != cornerRadius) layer.cornerRadius = cornerRadius;
  if (layer.mask != mask) layer.mask = mask;
}

- (void)updateBorderStrokeForLayer:(CAShapeLayer *)shapeLayer
                            bounds:(CGRect)bounds
                             width:(CGFloat)width
                             color:(UIColor *)color
                             style:(RCTBorderStyle)style
{
  switch (style) {
    case RCTBorderStyleDotted:
      if (![shapeLayer.lineDashPattern isEqualToArray:RNSharedElementDottedPattern]) {
        shapeLayer.lineDashPattern = RNSharedElementDottedPattern;
      }
      if (shapeLayer.lineCap != kCALineCapRound) {
        shapeLayer.lineCap = kCALineCapRound;
      }
      break;
    case RCTBorderStyleDashed:
      if (![shapeLayer.lineDashPattern isEqualToArray:RNSharedElementDashedPattern]) {
        shapeLayer.lineDashPattern = RNSharedElementDashedPattern;
      }
      if (shapeLayer.lineCap != kCALineCapButt) {
        shapeLayer.lineCap = kCALineCapButt;
      }
      break;
    case RCTBorderStyleUnset:
    case RCTBorderStyleSolid:
      if (shapeLayer.lineDashPattern != nil) shapeLayer.lineDashPattern = nil;
      if (shapeLayer.lineCap != kCALineCapButt) {
        shapeLayer.lineCap = kCALineCapButt;
      }
      break;
  }

  CGFloat effectiveWidth = MIN(
    MAX(0.0f, width),
    MIN(bounds.size.width, bounds.size.height)
  );
  if (effectiveWidth <= CGFLOAT_EPSILON ||
      color == nil || CGColorGetAlpha(color.CGColor) <= CGFLOAT_EPSILON ||
      CGRectIsEmpty(bounds)) {
    shapeLayer.path = nil;
    shapeLayer.lineWidth = 0.0f;
    shapeLayer.strokeColor = UIColor.clearColor.CGColor;
    return;
  }

  // CAShapeLayer centers its stroke on the path. Inset both the path and its
  // per-corner radii by half the width so the outer and inner curves exactly
  // match the CSS border box instead of masking half a CALayer border away.
  CGFloat halfWidth = effectiveWidth / 2.0f;
  UIEdgeInsets strokeInsets = UIEdgeInsetsMake(
    halfWidth,
    halfWidth,
    halfWidth,
    halfWidth
  );
  CGRect pathBounds = UIEdgeInsetsInsetRect(bounds, strokeInsets);
  RCTCornerInsets cornerInsets = RCTGetCornerInsets(
    [self radiiForBounds:bounds],
    strokeInsets
  );
  CGPathRef path = RCTPathCreateWithRoundedRect(
    pathBounds,
    cornerInsets,
    NULL,
    NO
  );
  shapeLayer.path = path;
  CGPathRelease(path);
  shapeLayer.lineWidth = effectiveWidth;
  shapeLayer.strokeColor = color.CGColor;
}

- (void)updateShadowPathForLayer:(CALayer *)layer bounds:(CGRect)bounds
{
  RCTCornerRadii radii = [self radiiForBounds:bounds];
  
  BOOL hasShadow = layer.shadowOpacity * CGColorGetAlpha(layer.shadowColor) > 0;
  if (!hasShadow) {
    layer.shadowPath = nil;
    return;
  }
  
  RCTCornerInsets cornerInsets = RCTGetCornerInsets(radii, UIEdgeInsetsZero);
  CGPathRef path = RCTPathCreateWithRoundedRect(bounds, cornerInsets, NULL, NO);
  layer.shadowPath = path;
  CGPathRelease(path);
}

- (RCTCornerRadii)radiiForBounds:(CGRect)bounds;
{
  if (!_invalidated && CGRectEqualToRect(_cachedBounds, bounds)) {
    return _cachedRadii;
  }
  
  const BOOL isRTL = _layoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
  const CGFloat radius = MAX(0, _radii[RNSharedElementCornerAll]);
  RCTCornerRadii result;
  
  if ([[RCTI18nUtil sharedInstance] doLeftAndRightSwapInRTL]) {
    const CGFloat topStartRadius = RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerTopLeft], _radii[RNSharedElementCornerTopStart]);
    const CGFloat topEndRadius = RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerTopRight], _radii[RNSharedElementCornerTopEnd]);
    const CGFloat bottomStartRadius = RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerBottomLeft], _radii[RNSharedElementCornerBottomStart]);
    const CGFloat bottomEndRadius = RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerBottomRight], _radii[RNSharedElementCornerBottomEnd]);
    
    const CGFloat directionAwareTopLeftRadius = isRTL ? topEndRadius : topStartRadius;
    const CGFloat directionAwareTopRightRadius = isRTL ? topStartRadius : topEndRadius;
    const CGFloat directionAwareBottomLeftRadius = isRTL ? bottomEndRadius : bottomStartRadius;
    const CGFloat directionAwareBottomRightRadius = isRTL ? bottomStartRadius : bottomEndRadius;
    
    result.topLeftHorizontal = RNSharedElementDefaultIfNegativeTo(radius, directionAwareTopLeftRadius);
    result.topRightHorizontal = RNSharedElementDefaultIfNegativeTo(radius, directionAwareTopRightRadius);
    result.bottomLeftHorizontal = RNSharedElementDefaultIfNegativeTo(radius, directionAwareBottomLeftRadius);
    result.bottomRightHorizontal = RNSharedElementDefaultIfNegativeTo(radius, directionAwareBottomRightRadius);
  } else {
    const CGFloat directionAwareTopLeftRadius = isRTL ? _radii[RNSharedElementCornerTopEnd] : _radii[RNSharedElementCornerTopStart];
    const CGFloat directionAwareTopRightRadius = isRTL ? _radii[RNSharedElementCornerTopStart] : _radii[RNSharedElementCornerTopEnd];
    const CGFloat directionAwareBottomLeftRadius = isRTL ? _radii[RNSharedElementCornerBottomEnd] : _radii[RNSharedElementCornerBottomStart];
    const CGFloat directionAwareBottomRightRadius = isRTL ? _radii[RNSharedElementCornerBottomStart] : _radii[RNSharedElementCornerBottomEnd];
    
    result.topLeftHorizontal =
    RNSharedElementDefaultIfNegativeTo(radius, RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerTopLeft], directionAwareTopLeftRadius));
    result.topRightHorizontal =
    RNSharedElementDefaultIfNegativeTo(radius, RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerTopRight], directionAwareTopRightRadius));
    result.bottomLeftHorizontal =
    RNSharedElementDefaultIfNegativeTo(radius, RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerBottomLeft], directionAwareBottomLeftRadius));
    result.bottomRightHorizontal = RNSharedElementDefaultIfNegativeTo(
                                                            radius, RNSharedElementDefaultIfNegativeTo(_radii[RNSharedElementCornerBottomRight], directionAwareBottomRightRadius));
  }
  
  // Get scale factors required to prevent radii from overlapping
  const CGFloat topScaleFactor = RCTZeroIfNaN(MIN(1, bounds.size.width / (result.topLeftHorizontal + result.topRightHorizontal)));
  const CGFloat bottomScaleFactor = RCTZeroIfNaN(MIN(1, bounds.size.width / (result.bottomLeftHorizontal + result.bottomRightHorizontal)));
  const CGFloat rightScaleFactor = RCTZeroIfNaN(MIN(1, bounds.size.height / (result.topRightHorizontal + result.bottomRightHorizontal)));
  const CGFloat leftScaleFactor = RCTZeroIfNaN(MIN(1, bounds.size.height / (result.topLeftHorizontal + result.bottomLeftHorizontal)));
  
  result.topLeftHorizontal *= MIN(topScaleFactor, leftScaleFactor);
  result.topRightHorizontal *= MIN(topScaleFactor, rightScaleFactor);
  result.bottomLeftHorizontal *= MIN(bottomScaleFactor, leftScaleFactor);
  result.bottomRightHorizontal *= MIN(bottomScaleFactor, rightScaleFactor);
  
  result.topLeftVertical = result.topLeftHorizontal;
  result.topRightVertical = result.topRightHorizontal;
  result.bottomLeftVertical = result.bottomLeftHorizontal;
  result.bottomRightVertical = result.bottomRightHorizontal;
  
  _cachedBounds = bounds;
  _cachedRadii = result;
  _invalidated = NO;
  
  return result;
}

@end
