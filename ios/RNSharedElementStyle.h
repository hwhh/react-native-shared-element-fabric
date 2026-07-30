//
//  RNSharedElementStyle_h
//  react-native-shared-element
//

#ifndef RNSharedElementStyle_h
#define RNSharedElementStyle_h

#import <UIKit/UIKit.h>
#import "RNSharedElementCornerRadii.h"

// Pre-extracted RGBA components of one style color. Extraction via
// -getRed:green:blue:alpha: happens once per color OBJECT (styles are
// immutable endpoint captures; the interpolation target only re-extracts
// after an actual color change), never per progress frame.
typedef struct RNSharedElementColorComponents {
  CGFloat red;
  CGFloat green;
  CGFloat blue;
  CGFloat alpha;
} RNSharedElementColorComponents;

// Detects a CAShapeLayer mask whose path is exactly a uniform-radius rounded
// rect for its own bounding box, and returns that radius via *radius. Shared
// with RNSharedElementNode.m, which uses it to size the interior-crop chrome
// inset around Fabric mask-based clips.
FOUNDATION_EXPORT BOOL RNSharedElementUniformRadiusFromMask(
  CALayer *layer,
  CGFloat *radius);

@interface RNSharedElementStyle : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, assign) CGRect layout;
@property (nonatomic, assign) CGSize size;
@property (nonatomic, assign) CATransform3D transform;
@property (nonatomic, assign) UIViewContentMode contentMode;
@property (nonatomic, assign) CGFloat opacity;
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic, readonly) RNSharedElementCornerRadii *cornerRadii;
@property (nonatomic, assign) CGFloat borderWidth;
@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, assign) RCTBorderStyle borderStyle;
@property (nonatomic, assign) CGFloat shadowOpacity;
@property (nonatomic, assign) CGFloat shadowRadius;
@property (nonatomic, assign) CGSize shadowOffset;
@property (nonatomic, strong) UIColor *shadowColor;
- (instancetype)init;
- (instancetype)initWithView:(UIView*) view;
- (instancetype)initWithView:(UIView*)view
                 styleConfig:(NSDictionary<NSString*, id>*)styleConfig;

+ (NSString*) stringFromTransform:(CATransform3D) transform;
+ (CATransform3D) getAbsoluteViewTransform:(UIView*) view;
+ (UIColor*) getInterpolatedColor:(UIColor*)color1 color2:(UIColor*)color2 position:(CGFloat)position;
+ (RNSharedElementStyle*) getInterpolatedStyleInto:(RNSharedElementStyle*)result
                                             style1:(RNSharedElementStyle*)style1
                                             style2:(RNSharedElementStyle*)style2
                                           position:(CGFloat)position;
// Variant used by the transition's flight-constant endpoint cache: the two
// endpoint corner radii (evaluated against an effectively-unbounded rect, so
// the raw configured radii) are constant for a whole flight and are hoisted
// out of the per-frame path by the caller.
+ (RNSharedElementStyle*) getInterpolatedStyleInto:(RNSharedElementStyle*)result
                                             style1:(RNSharedElementStyle*)style1
                                             style2:(RNSharedElementStyle*)style2
                                           position:(CGFloat)position
                                             radii1:(RCTCornerRadii)radii1
                                             radii2:(RCTCornerRadii)radii2;
+ (RNSharedElementStyle*) getInterpolatedStyle:(RNSharedElementStyle*)style1 style2:(RNSharedElementStyle*)style2 position:(CGFloat) position;
// The raw configured corner radii, unscaled by any concrete bounds.
+ (RCTCornerRadii) unboundedCornerRadiiForStyle:(RNSharedElementStyle*)style;

@end

#endif
