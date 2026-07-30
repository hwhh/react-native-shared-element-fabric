//
//  RNSharedElementStyle.m
//  react-native-shared-element
//

#import "RNSharedElementStyle.h"
#import <React/RCTConvert.h>
#import <React/RCTView.h>
#import <math.h>

static NSNumber* RNSharedElementStyleNumber(
  NSDictionary<NSString*, id>* config,
  NSString* key)
{
  id value = config[key];
  return [value isKindOfClass:[NSNumber class]] ? value : nil;
}

static void RNSharedElementApplyConfiguredRadius(
  NSDictionary<NSString*, id>* config,
  NSString* key,
  RNSharedElementCorner corner,
  RNSharedElementCornerRadii* radii)
{
  NSNumber* value = RNSharedElementStyleNumber(config, key);
  if (value != nil) [radii setRadius:MAX(0.0, value.doubleValue) corner:corner];
}

static BOOL RNSharedElementLayerHasBorderRepresentation(CALayer *layer)
{
  return layer.borderColor != nil || fabs(layer.borderWidth) > CGFLOAT_EPSILON;
}

static BOOL RNSharedElementLayerHasShadowRepresentation(CALayer *layer)
{
  return layer.shadowColor != nil || layer.shadowPath != nil ||
    layer.shadowOpacity > 0.0f || layer.shadowRadius > 0.0f ||
    !CGSizeEqualToSize(layer.shadowOffset, CGSizeZero);
}

static BOOL RNSharedElementUniformRadiusFromMask(
  CALayer *layer,
  CGFloat *radius)
{
  if (![layer.mask isKindOfClass:[CAShapeLayer class]]) return NO;
  CGPathRef path = ((CAShapeLayer *)layer.mask).path;
  if (path == nil) return NO;

  CGRect bounds = CGPathGetPathBoundingBox(path);
  CGPoint start = CGPathGetCurrentPoint(path);
  if (CGRectIsEmpty(bounds) ||
      fabs(start.x - CGRectGetMinX(bounds)) > CGFLOAT_EPSILON) {
    return NO;
  }
  CGFloat candidate = start.y - CGRectGetMinY(bounds);
  if (candidate < 0.0f || candidate > MIN(bounds.size.width, bounds.size.height) / 2.0f) {
    return NO;
  }

  RCTCornerRadii radii = {
    .topLeftHorizontal = candidate,
    .topLeftVertical = candidate,
    .topRightHorizontal = candidate,
    .topRightVertical = candidate,
    .bottomLeftHorizontal = candidate,
    .bottomLeftVertical = candidate,
    .bottomRightHorizontal = candidate,
    .bottomRightVertical = candidate,
  };
  CGPathRef expected = RCTPathCreateWithRoundedRect(
    bounds,
    RCTGetCornerInsets(radii, UIEdgeInsetsZero),
    NULL,
    NO
  );
  BOOL matches = CGPathEqualToPath(path, expected);
  CGPathRelease(expected);
  if (matches) *radius = candidate;
  return matches;
}

static RNSharedElementCornerRadii *RNSharedElementLayerCornerRadii(
  CALayer *layer,
  UIUserInterfaceLayoutDirection layoutDirection)
{
  CGFloat radius = layer.cornerRadius;
  if (radius <= CGFLOAT_EPSILON &&
      !RNSharedElementUniformRadiusFromMask(layer, &radius)) {
    return nil;
  }

  RNSharedElementCornerRadii *radii = [RNSharedElementCornerRadii new];
  radii.layoutDirection = layoutDirection;
  CACornerMask corners = layer.maskedCorners;
  CACornerMask allCorners = kCALayerMinXMinYCorner |
    kCALayerMaxXMinYCorner |
    kCALayerMinXMaxYCorner |
    kCALayerMaxXMaxYCorner;
  if (corners == 0 || corners == allCorners) {
    [radii setRadius:radius corner:RNSharedElementCornerAll];
  } else {
    [radii setRadius:(corners & kCALayerMinXMinYCorner) ? radius : 0.0f
              corner:RNSharedElementCornerTopLeft];
    [radii setRadius:(corners & kCALayerMaxXMinYCorner) ? radius : 0.0f
              corner:RNSharedElementCornerTopRight];
    [radii setRadius:(corners & kCALayerMinXMaxYCorner) ? radius : 0.0f
              corner:RNSharedElementCornerBottomLeft];
    [radii setRadius:(corners & kCALayerMaxXMaxYCorner) ? radius : 0.0f
              corner:RNSharedElementCornerBottomRight];
  }
  return radii;
}

@interface RNSharedElementStyle ()
- (void)applyStyleConfig:(NSDictionary<NSString*, id>*)config;
@end

// Cache slots for the three interpolated colors.
typedef enum {
  RNSharedElementColorSlotBackground = 0,
  RNSharedElementColorSlotBorder = 1,
  RNSharedElementColorSlotShadow = 2,
  RNSharedElementColorSlotCount = 3
} RNSharedElementColorSlot;

@implementation RNSharedElementStyle {
  // Per-slot RGBA extraction cache, keyed on the color OBJECT pointer. Endpoint
  // styles never reassign their colors after capture, and the interpolation
  // target's cache is written in lockstep with (or invalidated on) every
  // assignment below, so a pointer hit can never describe a different color.
  RNSharedElementColorComponents _slotComponents[RNSharedElementColorSlotCount];
  void* _slotColorKey[RNSharedElementColorSlotCount];
}

- (instancetype)init
{
  if ((self = [super init])) {
    _cornerRadii = [RNSharedElementCornerRadii new];
    _contentMode = UIViewContentModeScaleToFill;
    _opacity = 1.0f;
    _backgroundColor = UIColor.clearColor;
    _borderColor = UIColor.clearColor;
    _borderStyle = RCTBorderStyleSolid;
    _shadowColor = UIColor.clearColor;
  }
  return self;
}

- (instancetype)initWithView:(UIView*) view
{
  return [self initWithView:view styleConfig:nil];
}

- (instancetype)initWithView:(UIView*)view
                 styleConfig:(NSDictionary<NSString*, id>*)styleConfig
{
  if ((self = [self init])) {
    _view = view;
    _cornerRadii.layoutDirection = view.effectiveUserInterfaceLayoutDirection;

    // Seed values that Fabric may flatten or render through private layers.
    // Observable mounted values are sampled afterwards and therefore remain
    // authoritative even when they changed after the JS node was published.
    [self applyStyleConfig:styleConfig];

    CALayer* layer = view.layer;
    _size = view.bounds.size;
    _transform = [RNSharedElementStyle getAbsoluteViewTransform:view];
    _opacity = layer.opacity;
    if ([view isKindOfClass:[UIImageView class]]) {
      _contentMode = view.contentMode;
    }

    UIColor *mountedBackground = view.backgroundColor;
    if (mountedBackground != nil) {
      _backgroundColor = mountedBackground;
    } else if (layer.backgroundColor != nil) {
      _backgroundColor = [UIColor colorWithCGColor:layer.backgroundColor];
    }

    if (RNSharedElementLayerHasBorderRepresentation(layer)) {
      _borderWidth = MAX(0.0f, layer.borderWidth);
      _borderColor = layer.borderColor
        ? [UIColor colorWithCGColor:layer.borderColor]
        : UIColor.blackColor;
    }
    if (RNSharedElementLayerHasShadowRepresentation(layer)) {
      _shadowColor = layer.shadowColor
        ? [UIColor colorWithCGColor:layer.shadowColor]
        : UIColor.clearColor;
      _shadowOffset = layer.shadowOffset;
      _shadowRadius = layer.shadowRadius;
      _shadowOpacity = layer.shadowOpacity;
    }

    RNSharedElementCornerRadii *mountedRadii = RNSharedElementLayerCornerRadii(
      layer,
      view.effectiveUserInterfaceLayoutDirection
    );
    if (mountedRadii != nil) {
      _cornerRadii = mountedRadii;
    }

    // RCTView exposes its configured border values directly. This branch is
    // retained for nodeFromRef compatibility; Fabric component views use the
    // generalized layer + declarative-config path and require no private ivars.
    if ([view isKindOfClass:[RCTView class]]) {
      RCTView* rctView = (RCTView*) view;
      _cornerRadii = [RNSharedElementStyle cornerRadiiFromRCTView: rctView];
      _borderWidth = rctView.borderWidth >= 0.0f ? rctView.borderWidth : 0.0f;
      if (rctView.backgroundColor != nil) {
        _backgroundColor = rctView.backgroundColor;
      }
      _borderColor = rctView.borderColor ?: [UIColor clearColor];
      _borderStyle = rctView.borderStyle == RCTBorderStyleUnset
        ? RCTBorderStyleSolid
        : rctView.borderStyle;
    }
  }

  return self;
}

- (void)applyStyleConfig:(NSDictionary<NSString*, id>*)config
{
  if (config.count == 0) return;

  id backgroundColor = config[@"backgroundColor"];
  if (backgroundColor != nil && backgroundColor != NSNull.null) {
    UIColor* color = [RCTConvert UIColor:backgroundColor];
    if (color != nil) _backgroundColor = color;
  }
  id borderColor = config[@"borderColor"];
  if (borderColor != nil && borderColor != NSNull.null) {
    UIColor* color = [RCTConvert UIColor:borderColor];
    if (color != nil) _borderColor = color;
  }
  id shadowColor = config[@"shadowColor"];
  if (shadowColor != nil && shadowColor != NSNull.null) {
    UIColor* color = [RCTConvert UIColor:shadowColor];
    if (color != nil) _shadowColor = color;
  }

  NSNumber* borderWidth = RNSharedElementStyleNumber(config, @"borderWidth");
  if (borderWidth != nil) _borderWidth = MAX(0.0, borderWidth.doubleValue);
  NSString* borderStyle = [config[@"borderStyle"] isKindOfClass:[NSString class]]
    ? config[@"borderStyle"]
    : nil;
  if ([borderStyle isEqualToString:@"dotted"]) {
    _borderStyle = RCTBorderStyleDotted;
  } else if ([borderStyle isEqualToString:@"dashed"]) {
    _borderStyle = RCTBorderStyleDashed;
  } else if ([borderStyle isEqualToString:@"solid"]) {
    _borderStyle = RCTBorderStyleSolid;
  }
  NSNumber* shadowOpacity = RNSharedElementStyleNumber(config, @"shadowOpacity");
  if (shadowOpacity != nil) _shadowOpacity = MAX(0.0, shadowOpacity.doubleValue);
  NSNumber* shadowRadius = RNSharedElementStyleNumber(config, @"shadowRadius");
  if (shadowRadius != nil) _shadowRadius = MAX(0.0, shadowRadius.doubleValue);

  NSDictionary* shadowOffset = [config[@"shadowOffset"] isKindOfClass:[NSDictionary class]]
    ? config[@"shadowOffset"]
    : nil;
  NSNumber* shadowWidth = RNSharedElementStyleNumber(shadowOffset, @"width");
  NSNumber* shadowHeight = RNSharedElementStyleNumber(shadowOffset, @"height");
  if (shadowWidth != nil || shadowHeight != nil) {
    _shadowOffset = CGSizeMake(
      shadowWidth != nil ? shadowWidth.doubleValue : _shadowOffset.width,
      shadowHeight != nil ? shadowHeight.doubleValue : _shadowOffset.height
    );
  }

  NSString* resizeMode = [config[@"resizeMode"] isKindOfClass:[NSString class]]
    ? config[@"resizeMode"]
    : nil;
  if ([resizeMode isEqualToString:@"cover"]) {
    _contentMode = UIViewContentModeScaleAspectFill;
  } else if ([resizeMode isEqualToString:@"contain"]) {
    _contentMode = UIViewContentModeScaleAspectFit;
  } else if ([resizeMode isEqualToString:@"center"]) {
    _contentMode = UIViewContentModeCenter;
  } else if ([resizeMode isEqualToString:@"stretch"] ||
             [resizeMode isEqualToString:@"repeat"]) {
    _contentMode = UIViewContentModeScaleToFill;
  }

  RNSharedElementApplyConfiguredRadius(config, @"borderRadius", RNSharedElementCornerAll, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderTopStartRadius", RNSharedElementCornerTopStart, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderTopEndRadius", RNSharedElementCornerTopEnd, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderBottomStartRadius", RNSharedElementCornerBottomStart, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderBottomEndRadius", RNSharedElementCornerBottomEnd, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderTopLeftRadius", RNSharedElementCornerTopLeft, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderTopRightRadius", RNSharedElementCornerTopRight, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderBottomLeftRadius", RNSharedElementCornerBottomLeft, _cornerRadii);
  RNSharedElementApplyConfiguredRadius(config, @"borderBottomRightRadius", RNSharedElementCornerBottomRight, _cornerRadii);
}

+ (NSString*) stringFromTransform:(CATransform3D) transform {
  BOOL isAffine = CATransform3DIsAffine(transform);
  if (isAffine) {
    CGAffineTransform affine = CATransform3DGetAffineTransform(transform);
    return [NSString stringWithFormat:@"tx=%f, ty=%f, sx=%f, sy=%f, ro=%f",
            affine.tx, affine.ty, affine.a, affine.d, atan2f(affine.b, affine.a) * (180 / M_PI)];
  } else {
    return [NSString stringWithFormat:@"x=%f, y=%f, z=%f",
            transform.m41, transform.m42, transform.m43];
  }
}

+ (CATransform3D) getAbsoluteViewTransform:(UIView*) view
{
  CATransform3D transform = view.layer.transform;
  view = view.superview;
  while (view != nil) {
    transform = CATransform3DConcat(transform, view.layer.transform);
    view = view.superview;
  }
  return transform;
}

+ (UIColor*) getInterpolatedColor:(UIColor*)color1 color2:(UIColor*)color2 position:(CGFloat)position
{
  if (position <= 0.0f) return color1;
  if (position >= 1.0f) return color2;
  if (color1 == color2 || [color1 isEqual:color2] ||
      CGColorEqualToColor(color1.CGColor, color2.CGColor)) {
    return color1;
  }

  CGFloat red1, green1, blue1, alpha1;
  CGFloat red2, green2, blue2, alpha2;
  [color1 getRed:&red1 green:&green1 blue:&blue1 alpha:&alpha1];
  [color2 getRed:&red2 green:&green2 blue:&blue2 alpha:&alpha2];
  if (red1 == red2 && green1 == green2 && blue1 == blue2 && alpha1 == alpha2) {
    return color1;
  }
  CGFloat alpha = alpha1 + ((alpha2 - alpha1) * position);
  CGFloat red = red1 + ((red2 - red1) * position);
  CGFloat green = green1 + ((green2 - green1) * position);
  CGFloat blue = blue1 + ((blue2 - blue1) * position);
  if ((alpha1 == 0.0f) && (alpha2 != 0.0f)) {
    red = red2;
    green = green2;
    blue = blue2;
  } else if ((alpha2 == 0.0f) && (alpha1 != 0.0f)) {
    red = red1;
    green = green1;
    blue = blue1;
  }
  return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
}

static UIColor* RNSharedElementColorForSlot(
  RNSharedElementStyle* style,
  RNSharedElementColorSlot slot)
{
  switch (slot) {
    case RNSharedElementColorSlotBackground: return style.backgroundColor;
    case RNSharedElementColorSlotBorder: return style.borderColor;
    default: return style.shadowColor;
  }
}

static void RNSharedElementSetColorForSlot(
  RNSharedElementStyle* style,
  RNSharedElementColorSlot slot,
  UIColor* color)
{
  switch (slot) {
    case RNSharedElementColorSlotBackground: style.backgroundColor = color; break;
    case RNSharedElementColorSlotBorder: style.borderColor = color; break;
    default: style.shadowColor = color; break;
  }
}

static RNSharedElementColorComponents RNSharedElementComponentsForSlot(
  RNSharedElementStyle* style,
  RNSharedElementColorSlot slot,
  UIColor* color)
{
  if (style->_slotColorKey[slot] == (__bridge void*)color) {
    return style->_slotComponents[slot];
  }
  RNSharedElementColorComponents components = (RNSharedElementColorComponents){0, 0, 0, 0};
  if (color != nil) {
    [color getRed:&components.red
            green:&components.green
             blue:&components.blue
            alpha:&components.alpha];
  }
  style->_slotComponents[slot] = components;
  style->_slotColorKey[slot] = (__bridge void*)color;
  return components;
}

static BOOL RNSharedElementComponentsEqual(
  RNSharedElementColorComponents a,
  RNSharedElementColorComponents b)
{
  return a.red == b.red && a.green == b.green &&
    a.blue == b.blue && a.alpha == b.alpha;
}

// Mirrors +getInterpolatedColor:'s mixing rules — including the alpha-0 RGB
// snap that avoids fading through black — on pre-extracted components.
static RNSharedElementColorComponents RNSharedElementMixComponents(
  RNSharedElementColorComponents c1,
  RNSharedElementColorComponents c2,
  CGFloat position)
{
  RNSharedElementColorComponents mix;
  mix.alpha = c1.alpha + ((c2.alpha - c1.alpha) * position);
  mix.red = c1.red + ((c2.red - c1.red) * position);
  mix.green = c1.green + ((c2.green - c1.green) * position);
  mix.blue = c1.blue + ((c2.blue - c1.blue) * position);
  if ((c1.alpha == 0.0f) && (c2.alpha != 0.0f)) {
    mix.red = c2.red;
    mix.green = c2.green;
    mix.blue = c2.blue;
  } else if ((c2.alpha == 0.0f) && (c1.alpha != 0.0f)) {
    mix.red = c1.red;
    mix.green = c1.green;
    mix.blue = c1.blue;
  }
  return mix;
}

// Allocation-free color interpolation for the per-frame path. Endpoint colors
// are reused at the boundaries and whenever both endpoints resolve to the same
// components; a new UIColor is allocated ONLY when the interpolated components
// differ from what the target already holds.
static void RNSharedElementInterpolateColorSlot(
  RNSharedElementStyle* target,
  RNSharedElementStyle* style1,
  RNSharedElementStyle* style2,
  RNSharedElementColorSlot slot,
  CGFloat position)
{
  UIColor* color1 = RNSharedElementColorForSlot(style1, slot);
  UIColor* color2 = RNSharedElementColorForSlot(style2, slot);
  UIColor* current = RNSharedElementColorForSlot(target, slot);
  UIColor* endpoint = nil;
  BOOL useEndpoint = NO;
  if (position <= 0.0f || color1 == color2) {
    endpoint = color1;
    useEndpoint = YES;
  } else if (position >= 1.0f) {
    endpoint = color2;
    useEndpoint = YES;
  } else {
    RNSharedElementColorComponents c1 =
      RNSharedElementComponentsForSlot(style1, slot, color1);
    RNSharedElementColorComponents c2 =
      RNSharedElementComponentsForSlot(style2, slot, color2);
    if (RNSharedElementComponentsEqual(c1, c2)) {
      endpoint = color1;
      useEndpoint = YES;
    } else {
      RNSharedElementColorComponents mix =
        RNSharedElementMixComponents(c1, c2, position);
      // The target's cache is written in lockstep with every mixed-color
      // assignment, so a pointer hit proves the cached components describe the
      // color the target currently holds.
      if (current != nil &&
          target->_slotColorKey[slot] == (__bridge void*)current &&
          RNSharedElementComponentsEqual(target->_slotComponents[slot], mix)) {
        return;
      }
      UIColor* mixed = [UIColor colorWithRed:mix.red
                                       green:mix.green
                                        blue:mix.blue
                                       alpha:mix.alpha];
      RNSharedElementSetColorForSlot(target, slot, mixed);
      target->_slotComponents[slot] = mix;
      target->_slotColorKey[slot] = (__bridge void*)mixed;
      return;
    }
  }
  if (useEndpoint && current != endpoint) {
    RNSharedElementSetColorForSlot(target, slot, endpoint);
    // Invalidate rather than adopt: the endpoint's components may not have
    // been extracted yet, and a stale pointer/components pair must never
    // produce a false hit in the mixed path above.
    target->_slotColorKey[slot] = NULL;
  }
}

+ (RCTCornerRadii)unboundedCornerRadiiForStyle:(RNSharedElementStyle*)style
{
  CGRect radiiRect = CGRectMake(0, 0, 1000000, 1000000);
  return [style.cornerRadii radiiForBounds:radiiRect];
}

+ (RNSharedElementStyle*)getInterpolatedStyleInto:(RNSharedElementStyle*)style
                                            style1:(RNSharedElementStyle*)style1
                                            style2:(RNSharedElementStyle*)style2
                                          position:(CGFloat)position
{
  return [RNSharedElementStyle
    getInterpolatedStyleInto:style
                      style1:style1
                      style2:style2
                    position:position
                      radii1:[RNSharedElementStyle unboundedCornerRadiiForStyle:style1]
                      radii2:[RNSharedElementStyle unboundedCornerRadiiForStyle:style2]];
}

+ (RNSharedElementStyle*)getInterpolatedStyleInto:(RNSharedElementStyle*)style
                                            style1:(RNSharedElementStyle*)style1
                                            style2:(RNSharedElementStyle*)style2
                                          position:(CGFloat)position
                                            radii1:(RCTCornerRadii)radii1
                                            radii2:(RCTCornerRadii)radii2
{
  style.opacity = style1.opacity + ((style2.opacity - style1.opacity) * position);

  [style.cornerRadii setRadius:radii1.topLeftHorizontal + ((radii2.topLeftHorizontal - radii1.topLeftHorizontal) * position) corner:RNSharedElementCornerTopLeft];
  [style.cornerRadii setRadius:radii1.topRightHorizontal + ((radii2.topRightHorizontal - radii1.topRightHorizontal) * position) corner:RNSharedElementCornerTopRight];
  [style.cornerRadii setRadius:radii1.bottomLeftHorizontal + ((radii2.bottomLeftHorizontal - radii1.bottomLeftHorizontal) * position) corner:RNSharedElementCornerBottomLeft];
  [style.cornerRadii setRadius:radii1.bottomRightHorizontal + ((radii2.bottomRightHorizontal - radii1.bottomRightHorizontal) * position) corner:RNSharedElementCornerBottomRight];

  style.borderWidth = style1.borderWidth + ((style2.borderWidth - style1.borderWidth) * position);
  RNSharedElementInterpolateColorSlot(style, style1, style2, RNSharedElementColorSlotBorder, position);
  style.borderStyle = style1.borderStyle;
  RNSharedElementInterpolateColorSlot(style, style1, style2, RNSharedElementColorSlotBackground, position);
  style.shadowOpacity = style1.shadowOpacity + ((style2.shadowOpacity - style1.shadowOpacity) * position);
  style.shadowRadius = style1.shadowRadius + ((style2.shadowRadius - style1.shadowRadius) * position);
  style.shadowOffset = CGSizeMake(
                                  style1.shadowOffset.width + ((style2.shadowOffset.width - style1.shadowOffset.width) * position),
                                  style1.shadowOffset.height + ((style2.shadowOffset.height - style1.shadowOffset.height) * position)
                                  );
  RNSharedElementInterpolateColorSlot(style, style1, style2, RNSharedElementColorSlotShadow, position);
  return style;
}

+ (RNSharedElementStyle*)getInterpolatedStyle:(RNSharedElementStyle*)style1
                                        style2:(RNSharedElementStyle*)style2
                                      position:(CGFloat)position
{
  return [RNSharedElementStyle getInterpolatedStyleInto:[[RNSharedElementStyle alloc] init]
                                                   style1:style1
                                                   style2:style2
                                                 position:position];
}

+ (RNSharedElementCornerRadii *)cornerRadiiFromRCTView:(RCTView *)rctView
{
  RNSharedElementCornerRadii *cornerRadii = [RNSharedElementCornerRadii new];
  [cornerRadii setRadius:[rctView borderRadius] corner:RNSharedElementCornerAll];
  [cornerRadii setRadius:[rctView borderTopLeftRadius] corner:RNSharedElementCornerTopLeft];
  [cornerRadii setRadius:[rctView borderTopRightRadius] corner:RNSharedElementCornerTopRight];
  [cornerRadii setRadius:[rctView borderTopStartRadius] corner:RNSharedElementCornerTopStart];
  [cornerRadii setRadius:[rctView borderTopEndRadius] corner:RNSharedElementCornerTopEnd];
  [cornerRadii setRadius:[rctView borderBottomLeftRadius] corner:RNSharedElementCornerBottomLeft];
  [cornerRadii setRadius:[rctView borderBottomRightRadius] corner:RNSharedElementCornerBottomRight];
  [cornerRadii setRadius:[rctView borderBottomStartRadius] corner:RNSharedElementCornerBottomStart];
  [cornerRadii setRadius:[rctView borderBottomEndRadius] corner:RNSharedElementCornerBottomEnd];
  [cornerRadii setLayoutDirection:[rctView reactLayoutDirection]];
  return cornerRadii;
}

@end
