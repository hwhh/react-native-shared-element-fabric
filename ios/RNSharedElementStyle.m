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

@implementation RNSharedElementStyle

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

+ (RNSharedElementStyle*)getInterpolatedStyleInto:(RNSharedElementStyle*)style
                                            style1:(RNSharedElementStyle*)style1
                                            style2:(RNSharedElementStyle*)style2
                                          position:(CGFloat)position
{
  style.opacity = style1.opacity + ((style2.opacity - style1.opacity) * position);
  
  CGRect radiiRect = CGRectMake(0, 0, 1000000, 1000000);
  RCTCornerRadii radii1 = [style1.cornerRadii radiiForBounds:radiiRect];
  RCTCornerRadii radii2 = [style2.cornerRadii radiiForBounds:radiiRect];
  [style.cornerRadii setRadius:radii1.topLeftHorizontal + ((radii2.topLeftHorizontal - radii1.topLeftHorizontal) * position) corner:RNSharedElementCornerTopLeft];
  [style.cornerRadii setRadius:radii1.topRightHorizontal + ((radii2.topRightHorizontal - radii1.topRightHorizontal) * position) corner:RNSharedElementCornerTopRight];
  [style.cornerRadii setRadius:radii1.bottomLeftHorizontal + ((radii2.bottomLeftHorizontal - radii1.bottomLeftHorizontal) * position) corner:RNSharedElementCornerBottomLeft];
  [style.cornerRadii setRadius:radii1.bottomRightHorizontal + ((radii2.bottomRightHorizontal - radii1.bottomRightHorizontal) * position) corner:RNSharedElementCornerBottomRight];
  
  style.borderWidth = style1.borderWidth + ((style2.borderWidth - style1.borderWidth) * position);
  style.borderColor = [RNSharedElementStyle getInterpolatedColor:style1.borderColor color2:style2.borderColor position:position];
  style.borderStyle = style1.borderStyle;
  style.backgroundColor = [RNSharedElementStyle getInterpolatedColor:style1.backgroundColor color2:style2.backgroundColor position:position];
  style.shadowOpacity = style1.shadowOpacity + ((style2.shadowOpacity - style1.shadowOpacity) * position);
  style.shadowRadius = style1.shadowRadius + ((style2.shadowRadius - style1.shadowRadius) * position);
  style.shadowOffset = CGSizeMake(
                                  style1.shadowOffset.width + ((style2.shadowOffset.width - style1.shadowOffset.width) * position),
                                  style1.shadowOffset.height + ((style2.shadowOffset.height - style1.shadowOffset.height) * position)
                                  );
  style.shadowColor = [RNSharedElementStyle getInterpolatedColor:style1.shadowColor color2:style2.shadowColor position:position];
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
