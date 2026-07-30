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

static BOOL RNSharedElementCornerRadiiEqual(RCTCornerRadii a, RCTCornerRadii b)
{
  return a.topLeftHorizontal == b.topLeftHorizontal &&
    a.topLeftVertical == b.topLeftVertical &&
    a.topRightHorizontal == b.topRightHorizontal &&
    a.topRightVertical == b.topRightVertical &&
    a.bottomLeftHorizontal == b.bottomLeftHorizontal &&
    a.bottomLeftVertical == b.bottomLeftVertical &&
    a.bottomRightHorizontal == b.bottomRightHorizontal &&
    a.bottomRightVertical == b.bottomRightVertical;
}

@implementation RNSharedElementCornerRadii {
  CGFloat _radii[RADII_COUNT];
  BOOL _invalidated;
  CGRect _cachedBounds;
  RCTCornerRadii _cachedRadii;
  // Last shadow path applied through -updateShadowPathForLayer:. Keyed on the
  // raw layer pointer (compared, never dereferenced) so the CGPath is rebuilt
  // only when the layer, bounds, or resolved radii actually change.
  void *_shadowPathLayerKey;
  CGRect _shadowPathBounds;
  RCTCornerRadii _shadowPathRadii;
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
  RCTCornerRadii radii = [self radiiForBounds:bounds];
  CGFloat effectiveWidth = MIN(
    MAX(0.0f, width),
    MIN(bounds.size.width, bounds.size.height)
  );
  BOOL visible = effectiveWidth > CGFLOAT_EPSILON &&
    color != nil && CGColorGetAlpha(color.CGColor) > CGFLOAT_EPSILON &&
    !CGRectIsEmpty(bounds);

  // Uniform solid borders render through plain CALayer border properties: no
  // rounded-rect CGPath allocation per progress tick. Visual parity: React
  // Native itself renders a uniform solid border on the endpoint views with
  // CALayer border rendering, so this route matches the endpoints more
  // closely than a stroked path; geometrically both draw outer radius R and
  // inner radius max(0, R - W), and for R < W/2 (hairline radii) the layer
  // border draws the small outer curve that a zero-radius inset stroke path
  // would square off. The CSS-vs-iOS z-order caveat behind RCTView's
  // opaqueness checks does not apply: this layer lives on the renderer's
  // dedicated foreground border plane in either route. Dashed/dotted styles
  // and asymmetric per-corner radii keep the exact stroke-path route below.
  BOOL solid = style == RCTBorderStyleSolid || style == RCTBorderStyleUnset;
  if (solid && RCTCornerRadiiAreEqualAndSymmetrical(radii)) {
    if (shapeLayer.path != NULL) shapeLayer.path = nil;
    if (shapeLayer.lineWidth != 0.0f) shapeLayer.lineWidth = 0.0f;
    if (shapeLayer.lineDashPattern != nil) shapeLayer.lineDashPattern = nil;
    CGColorRef clearColor = UIColor.clearColor.CGColor;
    if (shapeLayer.strokeColor != clearColor) shapeLayer.strokeColor = clearColor;
    if (shapeLayer.cornerRadius != radii.topLeftHorizontal) {
      shapeLayer.cornerRadius = radii.topLeftHorizontal;
    }
    CGFloat borderWidth = visible ? effectiveWidth : 0.0f;
    if (shapeLayer.borderWidth != borderWidth) {
      shapeLayer.borderWidth = borderWidth;
    }
    CGColorRef borderColor = visible ? color.CGColor : clearColor;
    if (shapeLayer.borderColor != borderColor) {
      shapeLayer.borderColor = borderColor;
    }
    return;
  }

  // Stroke-path route. Reset the layer-border representation first so a route
  // switch mid-flight (radii interpolating between asymmetric and symmetric)
  // can never draw both rings at once.
  if (shapeLayer.borderWidth != 0.0f) shapeLayer.borderWidth = 0.0f;
  if (shapeLayer.borderColor != NULL) shapeLayer.borderColor = NULL;
  if (shapeLayer.cornerRadius != 0.0f) shapeLayer.cornerRadius = 0.0f;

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

  if (!visible) {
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
    radii,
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
  BOOL hasShadow = layer.shadowOpacity * CGColorGetAlpha(layer.shadowColor) > 0;
  if (!hasShadow) {
    if (layer.shadowPath != NULL) layer.shadowPath = nil;
    _shadowPathLayerKey = NULL;
    return;
  }

  RCTCornerRadii radii = [self radiiForBounds:bounds];
  // Skip the CGPath allocation entirely when this exact layer already carries
  // the path for these bounds and radii — the common case whenever a flight
  // animates position but not size/radius, and every tick at rest. The
  // shadowPath != NULL check protects against anything having cleared the
  // path behind this cache.
  if (_shadowPathLayerKey == (__bridge void *)layer &&
      CGRectEqualToRect(_shadowPathBounds, bounds) &&
      RNSharedElementCornerRadiiEqual(_shadowPathRadii, radii) &&
      layer.shadowPath != NULL) {
    return;
  }

  RCTCornerInsets cornerInsets = RCTGetCornerInsets(radii, UIEdgeInsetsZero);
  CGPathRef path = RCTPathCreateWithRoundedRect(bounds, cornerInsets, NULL, NO);
  layer.shadowPath = path;
  CGPathRelease(path);
  _shadowPathLayerKey = (__bridge void *)layer;
  _shadowPathBounds = bounds;
  _shadowPathRadii = radii;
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
