//
//  RNSharedElementNode.m
//  react-native-shared-element
//

#import <UIKit/UIKit.h>
#import <React/RCTView.h>
#import "RNSharedElementNode.h"
#import "RNSharedElementContent.h"
#import "RNSharedElementRegistry.h"
#import "RNSharedElementSnapshotGeometry.h"
#import "RNSharedElementStyle.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

#define RNSE_MAX_CAPTURE_PIXELS 4194304.0
#define RNSE_DEFAULT_HIERARCHY_CAPTURE_PIXELS 2097152.0

@interface RNSharedElementNodeResolvedSource : NSObject
@property (nonatomic, readonly) UIView* view;
@property (nonatomic, readonly) BOOL hasChildImageView;
- (instancetype)initWithView:(UIView*) view hasChildImageView:(BOOL)hasChildImageView;
@end

// Acquire returns an opaque owner token (currently the visibility-lease
// generation at acquire time); release must present that same token. A
// stale token — minted before a Fabric recycle/invalidate bumped the
// generation — is a no-op on release, so a late release from a node that
// no longer owns the current lease cannot un-hide a view a DIFFERENT node
// has legitimately leased since the recycle.
@protocol RNSharedElementVisibilityLeasing <NSObject>
- (id)rnse_acquireVisibilityLease;
- (void)rnse_releaseVisibilityLease:(id)token;
- (CGFloat)rnse_requestedOpacity;
@end

@interface RNSharedElementNodeRequest ()
@property (nonatomic, weak, readwrite) id token;
@property (nonatomic, weak) id<RNSharedElementDelegate> delegate;
@property (nonatomic, assign, getter=isCancelled) BOOL cancelled;
@end

@implementation RNSharedElementNodeRequest
@end

@implementation RNSharedElementNodeResolvedSource
- (instancetype)initWithView:(UIView*) view hasChildImageView:(BOOL)hasChildImageView
{
  _view = view;
  _hasChildImageView = hasChildImageView;
  return self;
}
+ (instancetype)sourceWithView:(UIView*) view {
  return [[RNSharedElementNodeResolvedSource alloc]initWithView:view hasChildImageView:NO];
}
+ (instancetype)sourceWithView:(UIView*) view hasChildImageView:(BOOL)hasChildImageView {
  return [[RNSharedElementNodeResolvedSource alloc]initWithView:view hasChildImageView:hasChildImageView];
}
- (UIView*) contentView {
  return (_hasChildImageView && _view.subviews.count) ? _view.subviews[0] : _view;
}
@end

@implementation RNSharedElementNode
{
  long _refCount;
  long _hideRefCount;
  
  NSMutableArray<RNSharedElementNodeRequest*>* _contentRequests;
  
  NSMutableArray<RNSharedElementNodeRequest*>* _styleRequests;
  
  CADisplayLink* _displayLink;
  
  __weak UIView* _sourceView;
  RNSharedElementNodeResolvedSource* _resolvedSource;
  // The exact UIImageView instance the "image" KVO observer is currently
  // registered on. contentView (and the descendant image-view lookup inside
  // it) walks the LIVE view hierarchy and can resolve to a different object
  // across calls (e.g. an ImageBackground-style inner image remounting), so
  // removal must target this stored reference, never a freshly recomputed one.
  __weak UIView* _observedContentView;
  __weak UIView* _leasedView;
  BOOL _leasedViewWasHidden;
  CGFloat _leasedViewOpacity;
  id _leaseToken;
  NSDictionary<NSString*, id>* _styleConfig;
}

@synthesize reactTag = _reactTag;
@synthesize nodeKey = _nodeKey;

NSArray* _imageResolvers;

static BOOL RNSharedElementIsReactContainer(UIView* view)
{
  static Class fabricViewClass;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    fabricViewClass = NSClassFromString(@"RCTViewComponentView");
  });
  return [view isKindOfClass:[RCTView class]] ||
    (fabricViewClass != Nil && [view isKindOfClass:fabricViewClass]);
}

static BOOL RNSharedElementCanCaptureChildLayers(UIView* view)
{
  BOOL isReactContainer = RNSharedElementIsReactContainer(view);
  if (!isReactContainer) return NO;

  // A parent-owned contents image is not separable from its child hierarchy.
  // Preserve those pixels with the full-layer fallback instead of silently
  // dropping custom drawing while trying to isolate container chrome.
  NSArray<CALayer *> *sublayers = view.layer.sublayers ?: @[];
  if (view.subviews.count == 0 || view.layer.contents != nil ||
      view.layer.mask != nil ||
      sublayers.count != view.subviews.count ||
      !CATransform3DIsIdentity(view.layer.sublayerTransform)) {
    return NO;
  }
  for (CALayer *childLayer in sublayers) {
    BOOL belongsToSubview = NO;
    for (UIView *subview in view.subviews) {
      if (subview.layer == childLayer) {
        belongsToSubview = YES;
        break;
      }
    }
    BOOL hasShadow = childLayer.shadowColor != nil &&
      childLayer.shadowOpacity * CGColorGetAlpha(childLayer.shadowColor) > 0;
    if (!belongsToSubview || hasShadow || childLayer.zPosition != 0.0f ||
        !CATransform3DIsAffine(childLayer.transform)) {
      return NO;
    }
  }
  return YES;
}

static void RNSharedElementRenderChildLayers(UIView* view, CGContextRef context)
{
  // The layer array is the compositor's drawing order. Capture that order
  // rather than assuming React's subview array has not been reordered.
  for (CALayer *childLayer in view.layer.sublayers) {
    if (childLayer.hidden || childLayer.opacity == 0.0f) continue;

    CGAffineTransform transform = RNSharedElementLayerToParentTransform(
      childLayer.bounds,
      childLayer.position,
      childLayer.anchorPoint,
      CATransform3DGetAffineTransform(childLayer.transform)
    );
    CGContextSaveGState(context);
    CGContextConcatCTM(context, transform);
    [childLayer renderInContext:context];
    CGContextRestoreGState(context);
  }
}

static BOOL RNSharedElementHasOpaqueFill(UIView *view)
{
  CALayer *layer = view.layer;
  CGColorRef backgroundColor = layer.backgroundColor;
  // Rounded corners are clipped again by the transition-owned corner mask, so
  // an opaque fill is sufficient inside that shape. A custom mask may contain
  // arbitrary holes and therefore cannot use the opaque dissolve fast path.
  return layer.mask == nil && backgroundColor != nil &&
    CGColorGetAlpha(backgroundColor) >= (1.0f - CGFLOAT_EPSILON);
}

static CGFloat RNSharedElementCaptureScale(
  CGRect bounds,
  CGFloat preferredScale);
static CGFloat RNSharedElementCaptureScaleWithPixelBudget(
  CGRect bounds,
  CGFloat preferredScale,
  NSInteger requestedMaxPixels);
static void RNSharedElementRenderLayerWithoutRootOpacity(
  CALayer *layer,
  CGContextRef context);

static void RNSharedElementAnalyzeHierarchyPixels(
  UIImage *image,
  BOOL *outHasVisiblePixel,
  BOOL *outHasContentVariation)
{
  *outHasVisiblePixel = NO;
  *outHasContentVariation = NO;
  CGImageRef source = image.CGImage;
  if (source == nil) return;

  enum { sampleSize = 16 };
  uint8_t pixels[sampleSize * sampleSize * 4] = {0};
  CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
  CGContextRef context = CGBitmapContextCreate(
    pixels,
    sampleSize,
    sampleSize,
    8,
    sampleSize * 4,
    colorSpace,
    kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big
  );
  CGColorSpaceRelease(colorSpace);
  if (context == nil) return;

  CGContextDrawImage(
    context,
    CGRectMake(0, 0, sampleSize, sampleSize),
    source
  );
  CGContextRelease(context);
  BOOL hasVisiblePixel = NO;
  BOOL hasReferencePixel = NO;
  BOOL hasContentVariation = NO;
  uint8_t reference[4] = {0};
  for (NSUInteger index = 0; index < sizeof(pixels); index += 4) {
    if (pixels[index + 3] == 0) continue;
    hasVisiblePixel = YES;
    if (!hasReferencePixel) {
      memcpy(reference, &pixels[index], sizeof(reference));
      hasReferencePixel = YES;
      continue;
    }
    for (NSUInteger channel = 0; channel < 4; channel++) {
      int delta = (int)pixels[index + channel] - (int)reference[channel];
      if (abs(delta) > 2) {
        hasContentVariation = YES;
        break;
      }
    }
    if (hasContentVariation) break;
  }
  *outHasVisiblePixel = hasVisiblePixel;
  *outHasContentVariation = hasContentVariation;
}

// View classes whose committed hierarchy provably failed to replay through
// drawViewHierarchyInRect: (had descendants, drew flat). Fabric container
// hosts land here on their first capture; every later capture of the same
// class then skips both the doomed hierarchy draw and its blank-detect
// downsample — for full-screen backdrops that halves a multi-frame,
// main-thread raster hitch at transition start. Main-thread only.
static NSMutableSet<NSString *> *RNSharedElementHierarchyDrawBlankClasses(void)
{
  static NSMutableSet<NSString *> *classes;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    classes = [[NSMutableSet alloc] init];
  });
  return classes;
}

// Provisional per-class count of blank hierarchy-draw observations. A single
// flat draw is cheap to hit legitimately (e.g. a still-loading thumbnail's
// placeholder frame is genuinely blank, not a Fabric replay failure), so
// poisoning the class on that alone degrades every later, otherwise-fine
// capture of the same class. Two independent observations are required
// before a class is cached into RNSharedElementHierarchyDrawBlankClasses.
// Main-thread only.
static NSCountedSet<NSString *> *RNSharedElementHierarchyBlankObservationCounts(void)
{
  static NSCountedSet<NSString *> *counts;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    counts = [[NSCountedSet alloc] init];
  });
  return counts;
}

#define RNSE_HIERARCHY_BLANK_POISON_THRESHOLD 2

// Every Nth capture of an already-poisoned class re-attempts the real
// hierarchy draw instead of going straight past it, so a class poisoned by a
// transient state (e.g. only ever captured while a placeholder was showing)
// can prove itself fixed and be un-poisoned. The other (N-1)/N captures keep
// skipping the draw entirely — that skip is the whole point of the cache.
#define RNSE_HIERARCHY_BLANK_RETRY_INTERVAL 8

static NSMutableDictionary<NSString *, NSNumber *> *RNSharedElementHierarchyBlankRetryCounters(void)
{
  static NSMutableDictionary<NSString *, NSNumber *> *counters;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    counters = [[NSMutableDictionary alloc] init];
  });
  return counters;
}

// Whether this capture should attempt the real hierarchy draw. Unpoisoned
// classes always do; a poisoned class only retries on every Nth capture, so
// the class can self-heal (see the successful-draw branch below) without
// losing most of the caching benefit.
static BOOL RNSharedElementShouldAttemptHierarchyDraw(NSString *viewClassName)
{
  if (![RNSharedElementHierarchyDrawBlankClasses() containsObject:viewClassName]) {
    return YES;
  }
  NSMutableDictionary<NSString *, NSNumber *> *counters =
    RNSharedElementHierarchyBlankRetryCounters();
  NSUInteger attempt = counters[viewClassName].unsignedIntegerValue + 1;
  counters[viewClassName] = @(attempt);
  return (attempt % RNSE_HIERARCHY_BLANK_RETRY_INTERVAL) == 0;
}

/**
 * The interior of a drawn hierarchy image, past the root's own chrome. Root
 * background, border ring, and corner anti-aliasing all survive a hierarchy
 * draw whose DESCENDANTS silently failed to replay, so only pixels inside
 * this region can prove that child content was actually captured. Returns nil
 * when the interior is too small to judge (then the whole-image analysis is
 * the only available evidence).
 */
static UIImage *RNSharedElementHierarchyInteriorCrop(UIImage *image, UIView *view)
{
  CALayer *layer = view.layer;
  // cornerRadius/borderWidth alone miss Fabric mask-based clips (e.g.
  // non-uniform per-corner radii applied as a CAShapeLayer mask, common for
  // top-rounded sheets): without this, the interior crop includes the
  // masked-off corner chrome and the flat-draw detection below is inert for
  // those views. RNSharedElementUniformRadiusFromMask leaves maskRadius
  // untouched (0) for masks it can't characterize as a uniform rounded rect.
  CGFloat maskRadius = 0.0f;
  if (layer.mask != nil) {
    RNSharedElementUniformRadiusFromMask(layer, &maskRadius);
  }
  CGFloat inset = MAX(MAX(layer.borderWidth, layer.cornerRadius), maskRadius) + 1.0f;
  CGRect bounds = view.bounds;
  CGRect interior = CGRectInset(bounds, inset, inset);
  if (interior.size.width < 8.0f || interior.size.height < 8.0f) return nil;
  CGImageRef source = image.CGImage;
  if (source == nil) return nil;
  CGFloat scaleX = (CGFloat)CGImageGetWidth(source) / MAX(bounds.size.width, 1.0f);
  CGFloat scaleY = (CGFloat)CGImageGetHeight(source) / MAX(bounds.size.height, 1.0f);
  CGRect pixelRect = CGRectMake(
    (interior.origin.x - bounds.origin.x) * scaleX,
    (interior.origin.y - bounds.origin.y) * scaleY,
    interior.size.width * scaleX,
    interior.size.height * scaleY
  );
  CGImageRef crop = CGImageCreateWithImageInRect(source, pixelRect);
  if (crop == nil) return nil;
  UIImage *result = [UIImage imageWithCGImage:crop];
  CGImageRelease(crop);
  return result;
}

static RNSharedElementContent *RNSharedElementCaptureHierarchy(
  UIView *view,
  NSInteger hierarchyCapturePixelBudget)
{
  // UIKit's lightweight render-server replicant is safe for ordinary native
  // views. Fabric component views with children can return a non-nil but empty
  // replicant, so never treat that object alone as proof of captured pixels.
  if (!RNSharedElementIsReactContainer(view)) {
    UIView *snapshot = [view snapshotViewAfterScreenUpdates:NO];
    if (snapshot != nil) {
      snapshot.userInteractionEnabled = NO;
      return [[RNSharedElementContent alloc]
        initWithData:snapshot
        type:RNSharedElementContentTypeSnapshotView
        insets:UIEdgeInsetsZero
        includesChrome:YES
        opaque:RNSharedElementHasOpaqueFill(view)];
    }
  }

  // Capture the committed on-screen hierarchy without forcing a new screen
  // update. The coordinator's foreground/surface barriers place this request
  // on a later commit, after their visibility leases are already visible.
  CGRect bounds = view.bounds;
  UIGraphicsImageRendererFormat *format =
    [UIGraphicsImageRendererFormat preferredFormat];
  format.opaque = NO;
  format.scale = RNSharedElementCaptureScaleWithPixelBudget(
    bounds,
    format.scale,
    hierarchyCapturePixelBudget
  );
  UIGraphicsImageRenderer *renderer =
    [[UIGraphicsImageRenderer alloc] initWithBounds:bounds format:format];
  NSString *viewClassName = NSStringFromClass(view.class);
  BOOL requiresContentVariation =
    view.subviews.count > 0 || view.layer.sublayers.count > 0;
  UIImage *image = nil;
  UIImage *modelLayerFallbackCandidate = nil;
  BOOL needsModelLayerFallback = YES;
  if (RNSharedElementShouldAttemptHierarchyDraw(viewClassName)) {
    __block BOOL complete = NO;
    image = [renderer imageWithActions:^(
      UIGraphicsImageRendererContext * _Nonnull rendererContext
    ) {
      (void)rendererContext;
      complete = [view drawViewHierarchyInRect:bounds afterScreenUpdates:NO];
    }];
    BOOL hasVisiblePixel = NO;
    BOOL hasContentVariation = NO;
    if (image != nil) {
      RNSharedElementAnalyzeHierarchyPixels(
        image, &hasVisiblePixel, &hasContentVariation);
    }
    // A flat Fabric replay of a chromed container (background + border +
    // rounded corners, children missing) still passes the whole-image checks:
    // the chrome is visible and its ring-vs-fill delta reads as variation.
    // Re-judge variation on the interior, where only descendant pixels can
    // appear.
    if (hasVisiblePixel && hasContentVariation && requiresContentVariation &&
        image != nil) {
      UIImage *interior = RNSharedElementHierarchyInteriorCrop(image, view);
      if (interior != nil) {
        BOOL interiorVisible = NO;
        BOOL interiorVariation = NO;
        RNSharedElementAnalyzeHierarchyPixels(
          interior, &interiorVisible, &interiorVariation);
        // An interior with no DETECTED variation is ambiguous: it's either a
        // genuine flat Fabric replay (children missing) or a successful draw
        // whose real content is low-contrast, under the sampler's per-channel
        // delta threshold. Discarding every such successful draw for the
        // lossy model-layer walk loses real (if subtle) content. Render the
        // model-layer candidate and compare interiors; only defer to it when
        // it demonstrably shows MORE — content the hierarchy draw's interior
        // does not. A tie (the fallback is no better) keeps the hierarchy
        // draw, which alone captures render-server-only effects the
        // model-layer walk cannot reproduce.
        if (!interiorVariation) {
          UIImage *fallbackCandidate = [renderer imageWithActions:^(
            UIGraphicsImageRendererContext * _Nonnull rendererContext
          ) {
            RNSharedElementRenderLayerWithoutRootOpacity(
              view.layer, rendererContext.CGContext);
          }];
          UIImage *fallbackInterior = fallbackCandidate != nil
            ? RNSharedElementHierarchyInteriorCrop(fallbackCandidate, view)
            : nil;
          BOOL fallbackInteriorVariation = NO;
          if (fallbackInterior != nil) {
            BOOL fallbackInteriorVisible = NO;
            RNSharedElementAnalyzeHierarchyPixels(
              fallbackInterior, &fallbackInteriorVisible,
              &fallbackInteriorVariation);
          }
          if (fallbackInteriorVariation) {
            hasContentVariation = NO;
            modelLayerFallbackCandidate = fallbackCandidate;
          }
        }
      }
    }
    needsModelLayerFallback =
      !complete || image == nil || !hasVisiblePixel ||
      (requiresContentVariation && !hasContentVariation);
    // Cache only on the strongest evidence: the draw claimed success yet
    // produced NO visible pixels for a hierarchy that has descendants — the
    // Fabric replay-failure signature. A legitimately uniform scene (solid
    // loading screen: visible but flat) and a transient !complete (not yet in
    // a window) must not permanently poison a class whose hierarchy draw
    // normally works. Even that signature only poisons after a SECOND
    // independent observation — see RNSharedElementHierarchyBlankObservationCounts.
    if (complete && requiresContentVariation && !hasVisiblePixel) {
      NSCountedSet<NSString *> *blankCounts =
        RNSharedElementHierarchyBlankObservationCounts();
      [blankCounts addObject:viewClassName];
      if ([blankCounts countForObject:viewClassName] >=
          RNSE_HIERARCHY_BLANK_POISON_THRESHOLD) {
        [RNSharedElementHierarchyDrawBlankClasses() addObject:viewClassName];
      }
    } else if (complete && !needsModelLayerFallback) {
      // A successful hierarchy draw disproves the replay-failure signature
      // for this class (whether freshly observed or via the periodic retry
      // above) — forget any poisoned/provisional state so future captures
      // stop paying, or re-incurring, the model-layer fallback cost.
      [RNSharedElementHierarchyDrawBlankClasses() removeObject:viewClassName];
      // NSCountedSet has no "remove all occurrences" API: removeObject:
      // only decrements its per-object count by one, so drain it explicitly.
      NSCountedSet<NSString *> *blankObservationCounts =
        RNSharedElementHierarchyBlankObservationCounts();
      while ([blankObservationCounts countForObject:viewClassName] > 0) {
        [blankObservationCounts removeObject:viewClassName];
      }
      [RNSharedElementHierarchyBlankRetryCounters()
        removeObjectForKey:viewClassName];
    }
  }
  if (needsModelLayerFallback) {
    // Some Fabric hosts cannot replay their presentation hierarchy into a
    // bitmap. Retain a nonblank model-layer scene instead of timing out the
    // transition; platform effects that exist only in the render server are
    // the deliberate fidelity limit of this last-resort path.
    if (modelLayerFallbackCandidate != nil) {
      image = modelLayerFallbackCandidate;
    } else {
      image = [renderer imageWithActions:^(
        UIGraphicsImageRendererContext * _Nonnull rendererContext
      ) {
        RNSharedElementRenderLayerWithoutRootOpacity(
          view.layer,
          rendererContext.CGContext
        );
      }];
    }
  }

  return [[RNSharedElementContent alloc]
    initWithData:image
    type:RNSharedElementContentTypeSnapshotImage
    insets:UIEdgeInsetsZero
    includesChrome:YES
    opaque:RNSharedElementHasOpaqueFill(view)];
}

static RNSharedElementContent *RNSharedElementCaptureChrome(void)
{
  // The renderer owns background, border, radius, opacity, and shadow as
  // interpolated native planes. An empty view satisfies the immutable content
  // barrier without copying any descendant pixels into those planes.
  UIView *dummyView = [[UIView alloc] initWithFrame:CGRectZero];
  dummyView.userInteractionEnabled = NO;
  dummyView.opaque = NO;
  dummyView.backgroundColor = UIColor.clearColor;
  return [[RNSharedElementContent alloc]
    initWithData:dummyView
    type:RNSharedElementContentTypeSnapshotView
    insets:UIEdgeInsetsZero
    includesChrome:NO
    opaque:NO];
}

static BOOL RNSharedElementLayerHasUnrepresentedImageEffects(CALayer *layer)
{
  return layer.mask != nil || layer.compositingFilter != nil ||
    layer.filters.count > 0 || layer.backgroundFilters.count > 0;
}

static BOOL RNSharedElementNestedImageViewIsNeutral(UIView *view)
{
  CALayer *layer = view.layer;
  // UIImageView always confines its contents to its own layer bounds; React
  // explicitly enables clipsToBounds on its otherwise-neutral Fabric image
  // leaf. That rectangular clip is reproduced by the raw clone.
  BOOL hasUnrepresentedClip =
    (view.clipsToBounds || layer.masksToBounds) &&
    ![view isKindOfClass:[UIImageView class]];
  BOOL hasBackground = layer.backgroundColor != nil &&
    CGColorGetAlpha(layer.backgroundColor) > 0.0f;
  BOOL hasBorder = layer.borderWidth > 0.0f && layer.borderColor != nil &&
    CGColorGetAlpha(layer.borderColor) > 0.0f;
  BOOL hasShadow = layer.shadowColor != nil &&
    layer.shadowOpacity * CGColorGetAlpha(layer.shadowColor) > 0.0f;
  return !view.hidden && fabs(layer.opacity - 1.0f) <= CGFLOAT_EPSILON &&
    CATransform3DIsIdentity(layer.transform) &&
    CATransform3DIsIdentity(layer.sublayerTransform) &&
    !hasUnrepresentedClip &&
    layer.cornerRadius <= CGFLOAT_EPSILON &&
    !hasBackground && !hasBorder && !hasShadow;
}

static BOOL RNSharedElementCanUseRawImage(
  UIView *resolvedView,
  UIImageView *imageView,
  NSDictionary<NSString *, id> *styleConfig)
{
  UIImage *image = imageView.image;
  if (image == nil || imageView.hidden ||
      imageView.highlighted || imageView.highlightedImage != nil ||
      imageView.isAnimating || imageView.animationImages.count > 0 ||
      imageView.highlightedAnimationImages.count > 0 ||
      image.renderingMode == UIImageRenderingModeAlwaysTemplate ||
      [styleConfig[@"resizeMode"] isEqual:@"repeat"]) {
    return NO;
  }
  if (@available(iOS 13.0, *)) {
    // Symbol/template rendering depends on the mounted view's tint and symbol
    // configuration; assigning the UIImage to a fresh clone is not equivalent.
    if (image.isSymbolImage || imageView.preferredSymbolConfiguration != nil) {
      return NO;
    }
  }

  // The resolved root's ordinary alpha/transform/corners are represented by
  // RNSharedElementStyle. Effects on a nested image path are not, so a raw
  // UIImage is safe only when every intermediate view is visually neutral.
  for (UIView *candidate = imageView; candidate != nil; candidate = candidate.superview) {
    if (candidate.maskView != nil ||
        RNSharedElementLayerHasUnrepresentedImageEffects(candidate.layer)) {
      return NO;
    }
    if (candidate == resolvedView) return YES;
    if (!RNSharedElementNestedImageViewIsNeutral(candidate)) return NO;
  }
  return NO;
}

static CGFloat RNSharedElementCaptureScale(CGRect bounds, CGFloat preferredScale)
{
  return RNSharedElementCaptureScaleWithPixelBudget(
    bounds,
    preferredScale,
    (NSInteger)RNSE_MAX_CAPTURE_PIXELS
  );
}

static CGFloat RNSharedElementCaptureScaleWithPixelBudget(
  CGRect bounds,
  CGFloat preferredScale,
  NSInteger requestedMaxPixels)
{
  CGFloat pointPixels = MAX(0.0f, bounds.size.width) *
    MAX(0.0f, bounds.size.height);
  if (pointPixels <= 0.0f || preferredScale <= 0.0f) return preferredScale;
  double maxPixels = requestedMaxPixels > 0
    ? MIN((double)requestedMaxPixels, RNSE_MAX_CAPTURE_PIXELS)
    : RNSE_DEFAULT_HIERARCHY_CAPTURE_PIXELS;
  double preferredPixels = pointPixels * preferredScale * preferredScale;
  if (preferredPixels <= maxPixels) return preferredScale;
  return (CGFloat)sqrt(maxPixels / pointPixels);
}

// Snapshot endpoints are frequently magnified in flight (a list card growing
// into a detail hero). At native scale that start-sized raster is upscaled the
// whole flight and the clone flies visibly soft, snapping sharp only at
// hand-off. Supersample SMALL endpoints so a ~2x growth still lands crisp;
// large endpoints keep native scale, and the absolute budget clamp above is
// always respected. Hierarchy/backdrop captures never magnify and must not
// pay for headroom, so they keep RNSharedElementCaptureScale (checked: that
// path only clamps DOWN to the pixel budget and grants no headroom).
//
// Headroom is granted by POINT AREA, tapering to none for card-sized sources:
// full 2x below ~128x128pt (title/amount runs, chips, avatars — the elements
// that really magnify ~2x in flights), none at/above ~200x200pt. Tradeoff:
// a mid/large endpoint that genuinely magnifies flies slightly softer than
// with unconditional 2x headroom, but a 378x113pt list card no longer rasters
// at scale 6 (2268x677 — 4x the pixels and capture cost of native scale 3)
// for a flight that barely magnifies it. The absolute headroom pixel budget
// remains as a secondary clamp, and headroom can never exceed 2x the
// preferred (device) scale.
#define RNSE_CAPTURE_GROWTH_HEADROOM 2.0
#define RNSE_CAPTURE_HEADROOM_MAX_PIXELS (RNSE_MAX_CAPTURE_PIXELS / 2.0)
#define RNSE_CAPTURE_HEADROOM_FULL_AREA 16384.0
#define RNSE_CAPTURE_HEADROOM_ZERO_AREA 40000.0

static CGFloat RNSharedElementSnapshotCaptureScale(
  CGRect bounds,
  CGFloat preferredScale)
{
  CGFloat baseScale = RNSharedElementCaptureScale(bounds, preferredScale);
  CGFloat pointPixels = MAX(0.0f, bounds.size.width) *
    MAX(0.0f, bounds.size.height);
  if (pointPixels <= 0.0f || baseScale <= 0.0f) return baseScale;
  // Area taper: 1.0 (full headroom) at/below FULL_AREA, 0.0 (no headroom)
  // at/above ZERO_AREA, linear in between.
  double taper = (RNSE_CAPTURE_HEADROOM_ZERO_AREA - (double)pointPixels) /
    (RNSE_CAPTURE_HEADROOM_ZERO_AREA - RNSE_CAPTURE_HEADROOM_FULL_AREA);
  taper = MAX(0.0, MIN(1.0, taper));
  double headroomFactor = 1.0 + ((RNSE_CAPTURE_GROWTH_HEADROOM - 1.0) * taper);
  double headroomScale = baseScale * headroomFactor;
  headroomScale = MIN(
    headroomScale,
    RNSE_CAPTURE_GROWTH_HEADROOM * (double)preferredScale
  );
  // Partial grant, mirroring Android's fitSnapshot: when the tapered
  // supersample would exceed the headroom budget, keep as much headroom as
  // fits instead of dropping to none.
  double headroomPixels = pointPixels * headroomScale * headroomScale;
  if (headroomPixels > RNSE_CAPTURE_HEADROOM_MAX_PIXELS) {
    headroomScale = sqrt(RNSE_CAPTURE_HEADROOM_MAX_PIXELS / pointPixels);
  }
  return (CGFloat)MAX(baseScale, headroomScale);
}

static void RNSharedElementRenderLayerWithoutRootOpacity(
  CALayer *layer,
  CGContextRef context)
{
  float rootOpacity = layer.opacity;
  if (rootOpacity == 1.0f) {
    [layer renderInContext:context];
    return;
  }

  // renderInContext bakes the root layer opacity into every captured pixel,
  // while the transition surface applies interpolated endpoint opacity. Make
  // the immutable raster opacity-neutral without changing UIView.alpha or
  // committing an intermediate model value to the render server. Core
  // Animation coalesces both writes in this disabled transaction; @finally
  // guarantees exact restoration even if a custom layer raises an exception.
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  @try {
    layer.opacity = 1.0f;
    [layer renderInContext:context];
  } @finally {
    layer.opacity = rootOpacity;
    [CATransaction commit];
  }
}

+ (void) setImageResolvers:(NSArray*) imageResolvers
{
  _imageResolvers = imageResolvers;
}

- (instancetype)initWithKey:(RNSharedElementNodeKey *)nodeKey view:(UIView*)view
{
  return [self initWithKey:nodeKey view:view styleConfig:nil];
}

- (instancetype)initWithKey:(RNSharedElementNodeKey*)nodeKey
                        view:(UIView*)view
                 styleConfig:(NSDictionary<NSString*, id>*)styleConfig
{
  if ((self = [super init])) {
    _nodeKey = nodeKey;
    _reactTag = @(nodeKey.reactTag);
    _sourceView = view;
    _isParent = nodeKey.isParent;
    _refCount = 1;
    _hideRefCount = 0;
    _contentRequests = nil;
    _styleRequests = nil;
    _displayLink = nil;
    _leasedView = nil;
    _leasedViewWasHidden = NO;
    _leasedViewOpacity = 1.0f;
    _leaseToken = nil;
    _styleConfig = [styleConfig copy];
    _resolvedSource = [RNSharedElementNodeResolvedSource sourceWithView:nil];
    [self updateResolvedSource:YES];
    if (_isParent) [self addStyleObservers:_sourceView];
  }
  return self;
}

- (void)updateStyleConfig:(NSDictionary<NSString*, id>*)styleConfig
{
  if (_styleConfig == styleConfig || [_styleConfig isEqualToDictionary:styleConfig]) return;
  _styleConfig = [styleConfig copy];
  if (_styleRequests != nil) [self updateStyle];
}

- (UIView*) view
{
  return _resolvedSource ? _resolvedSource.view : nil;
}

- (void) updateResolvedSource:(BOOL)noReset
{
  // isParent: the source is our collapsable={false} wrapper; the element is its
  // child. If Fabric flattening split the child into MULTIPLE sibling fragments
  // inside the wrapper, resolving to firstObject would drop the hoisted content
  // — fall back to the wrapper itself so style+content cover the whole subtree.
  UIView* parentResolved = _sourceView.subviews.count == 1 ? _sourceView.subviews.firstObject : _sourceView;
  RNSharedElementNodeResolvedSource* resolvedSource = noReset
  ? [RNSharedElementNode resolveSource:_isParent ? parentResolved : _sourceView]
  : [RNSharedElementNodeResolvedSource sourceWithView:nil];
  
  if ((_resolvedSource.view == resolvedSource.view) && (_resolvedSource.contentView == resolvedSource.contentView)) return;
  
  // Remove old observers
  if (_resolvedSource.view != nil && _resolvedSource.view != resolvedSource.view) {
    [self removeStyleObservers: _resolvedSource.view];
  }
  // Resolve the image view the NEW contentView would observe and compare it
  // against the instance we actually hold an observer on (_observedContentView),
  // not against the recomputed old/new contentView objects themselves — those
  // can both change identity across calls without _observedContentView ever
  // having been updated, which is exactly the stale-removal hazard here.
  UIView* nextObservedContentView = resolvedSource.contentView != nil
    ? [RNSharedElementContent imageViewFromView:resolvedSource.contentView]
    : nil;
  if (_observedContentView != nil && _observedContentView != nextObservedContentView) {
    [self removeContentObservers];
  }

  // Add new observers
  if (resolvedSource.view != nil && _resolvedSource.view != resolvedSource.view) {
    [self addStyleObservers:resolvedSource.view];
  }
  if (nextObservedContentView != nil && _observedContentView != nextObservedContentView) {
    [self addContentObservers:resolvedSource.contentView];
  }
  
  // Update resolved source
  _resolvedSource = resolvedSource;
  if (noReset && _hideRefCount > 0) [self acquireVisibilityLease];
}

- (UIView*)visibilityView
{
  return _isParent ? _sourceView : _resolvedSource.view;
}

- (BOOL)isExactSourceAttached
{
  UIView *sourceView = _sourceView;
  if (sourceView == nil || sourceView.window == nil) return NO;
  if (_nodeKey.mountGeneration <= 0) return YES;
  RNSharedElementRegistry *registry =
    [RNSharedElementRegistry registryForView:sourceView create:NO];
  return [registry resolveSurfaceId:_nodeKey.surfaceId
                                tag:_nodeKey.reactTag
                         generation:_nodeKey.mountGeneration] == sourceView;
}

- (BOOL)isSourceAttached
{
  return [self isExactSourceAttached];
}

- (void)acquireVisibilityLease
{
  if (![self isExactSourceAttached]) return;
  UIView* visibilityView = [self visibilityView];
  if (_leasedView == visibilityView) return;
  // A resolved-source swap while already concealed (Fabric view-flattening
  // re-parenting the node mid-capture, or an on-demand rearm) reveals the
  // previous view and conceals the new one. Both mutations land in one
  // disabled-actions transaction so they always composite in the same frame:
  // two independently-committed transactions could otherwise interleave with
  // an unrelated commit and let a frame show neither, or both, views.
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  [self releaseVisibilityLease];
  if (visibilityView != nil) {
    _leasedView = visibilityView;
    _leasedViewWasHidden = visibilityView.hidden;
    _leasedViewOpacity = visibilityView.layer.opacity;
    if ([visibilityView respondsToSelector:@selector(rnse_acquireVisibilityLease)]) {
      _leaseToken =
        [(id<RNSharedElementVisibilityLeasing>)visibilityView rnse_acquireVisibilityLease];
    } else {
      visibilityView.hidden = YES;
      visibilityView.layer.opacity = 0.0f;
    }
  }
  [CATransaction commit];
}

- (void)releaseVisibilityLease
{
  UIView* leasedView = _leasedView;
  id leaseToken = _leaseToken;
  if ([leasedView respondsToSelector:@selector(rnse_releaseVisibilityLease:)]) {
    [(id<RNSharedElementVisibilityLeasing>)leasedView rnse_releaseVisibilityLease:leaseToken];
  } else if (leasedView != nil) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    leasedView.hidden = _leasedViewWasHidden;
    leasedView.layer.opacity = _leasedViewOpacity;
    [CATransaction commit];
  }
  _leasedView = nil;
  _leasedViewWasHidden = NO;
  _leasedViewOpacity = 1.0f;
  _leaseToken = nil;
}

+ (RNSharedElementNodeResolvedSource*) resolveSource:(UIView*) view
{
  if (view == nil || _imageResolvers == nil) return [RNSharedElementNodeResolvedSource sourceWithView:view];
  
  // If the view is an ImageView, then use that.
  if ([RNSharedElementContent isKindOfImageView:view]) {
    return [RNSharedElementNodeResolvedSource sourceWithView:view];
  }
  
  // In case the view contains a single UIImageView child
  // which is also the same size as the parent, then
  // use child image-view. This fixes <ImageBackground>.
  UIView* subview = view;
  for (int i = 0; i < 2; i++) {
    if (subview.subviews.count != 1) break;
    subview = subview.subviews.firstObject;
    if ([RNSharedElementContent isKindOfImageView:subview]) {
      CGRect bounds = view.bounds;
      CGFloat borderWidth = -1.0f;
      if ([view isKindOfClass:[RCTView class]]) {
        borderWidth = ((RCTView*) view).borderWidth;
      } else if (RNSharedElementIsReactContainer(view)) {
        // Fabric views are not RCTView subclasses; the border lives on the layer.
        borderWidth = view.layer.borderWidth;
      }
      if (borderWidth > 0.0f) {
        bounds.origin.x += borderWidth;
        bounds.origin.y += borderWidth;
        bounds.size.width -= (borderWidth * 2.0f);
        bounds.size.height -= (borderWidth * 2.0f);
      }
      if (CGRectEqualToRect(subview.frame, bounds)) {
        //NSLog(@"RESOLVED IMAGE VIEW, frame: %@, bounds: %@", NSStringFromCGRect(subview.frame), NSStringFromCGRect(bounds));
        return [RNSharedElementNodeResolvedSource sourceWithView:view hasChildImageView:YES];
      }
    }
  }
  
  // Resolve the underlying ImageViews of well known
  // react-native libs (e.g. react-native-fast-image)
  for (NSArray* imageResolver in _imageResolvers) {
    NSArray* subviews = @[view];
    UIView* foundImageView = nil;
    for (NSString* name in imageResolver) {
      foundImageView = nil;
      for (UIView* subview in subviews) {
        if ([name isEqualToString:NSStringFromClass(subview.class)]) {
          foundImageView = subview;
          subviews = subview.subviews;
          break;
        }
      }
    }
    if (foundImageView != nil) {
      return [RNSharedElementNodeResolvedSource sourceWithView:foundImageView];
    }
  }
  return [RNSharedElementNodeResolvedSource sourceWithView:view];
}

- (void) addStyleObservers:(UIView*)view
{
  [view addObserver:self forKeyPath:@"bounds" options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context:nil];
  [view addObserver:self forKeyPath:@"frame" options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context:nil];
}

- (void) removeStyleObservers:(UIView*)view
{
  [view removeObserver:self forKeyPath:@"bounds"];
  [view removeObserver:self forKeyPath:@"frame"];
}

- (void) addContentObservers:(UIView*)view
{
  if (![RNSharedElementContent isKindOfImageView:view]) return;
  UIImageView* imageView = [RNSharedElementContent imageViewFromView:view];
  if (imageView == nil) return;
  [imageView addObserver:self forKeyPath:@"image" options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld context:nil];
  // Record the exact instance that was just observed. removeContentObservers
  // MUST remove from this same reference, never from a freshly recomputed
  // contentView/imageViewFromView lookup (see the ivar comment) — that
  // recomputation can silently resolve to a different, unobserved object
  // (e.g. after an ImageBackground-style inner image remounts), and
  // removeObserver:forKeyPath: on the wrong object is an NSRangeException.
  _observedContentView = imageView;
}

- (void) removeContentObservers
{
  UIView* observedView = _observedContentView;
  _observedContentView = nil;
  if (observedView == nil) return;
  [observedView removeObserver:self forKeyPath:@"image"];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
  //NSLog(@"observeValueForKeyPath: %@, changed: %@", keyPath, change);
  if ([keyPath isEqualToString:@"image"]) {
    [self updateContent];
  } else {
    [self updateStyle];
  }
}

- (void) setRefCount:(long)refCount {
  _refCount = refCount;
  if (_refCount == 0) {
    [self releaseVisibilityLease];
    if (_displayLink != nil) {
      [_displayLink removeFromRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
      _displayLink = nil;
    }
    [self updateResolvedSource:NO];
    if (_isParent && (_sourceView != nil)) {
      [self removeStyleObservers:_sourceView];
    }
  }
}

- (long) refCount {
  return _refCount;
}

- (void) setHideRefCount:(long)refCount
{
  long previousRefCount = _hideRefCount;
  _hideRefCount = refCount;
  if (previousRefCount == 0 && _hideRefCount > 0) [self acquireVisibilityLease];
  else if (previousRefCount > 0 && _hideRefCount == 0) [self releaseVisibilityLease];
}

- (long) hideRefCount
{
  return _hideRefCount;
}

- (RNSharedElementNodeRequest*)requestContent:(id<RNSharedElementDelegate>)delegate
                                        token:(id)token
{
  if (_contentRequests == nil) _contentRequests = [[NSMutableArray alloc]init];
  RNSharedElementNodeRequest* request = [RNSharedElementNodeRequest new];
  request.delegate = delegate;
  request.token = token;
  [_contentRequests addObject:request];
  
  [self updateContent];
  return request;
}

- (void) updateContent
{
  // Bail before resolving when no content request is pending, so an idle
  // bounds/frame/image KVO callback doesn't trigger a resolve walk + alloc.
  if (_contentRequests == nil) return;
  if (![self isExactSourceAttached]) return [self updateRetryLoop];
  // Update the resolved source
  [self updateResolvedSource:YES];
  RNSharedElementNodeResolvedSource* resolvedSource = _resolvedSource;
  UIView* view = resolvedSource.view;
  UIView* contentView = resolvedSource.contentView;
  if (view == nil) return [self updateRetryLoop];

  CGRect bounds = view.bounds;
  CGRect frame = contentView.frame;
  if (!bounds.size.width || !bounds.size.height) {
    // Fabric can resolve the exact native source before its first non-zero
    // layout. Keep the pending request on the bounded display-link retry path;
    // otherwise bounds KVO updates style only and content silently times out.
    return [self updateRetryLoop];
  }
  
  // Hierarchy and chrome policies are deliberately explicit. Hierarchy owns
  // every pixel for a fixed scene backdrop; chrome owns none of the descendant
  // pixels and leaves the surface to the interpolated style planes.
  if (_nodeKey.captureMode == RNSharedElementCaptureModeHierarchy ||
      _nodeKey.captureMode == RNSharedElementCaptureModeChrome) {
    // Snapshot UIView instances have one superview, so every pending request
    // needs its own content object — but a rasterized UIImage is immutable and
    // shareable. Rasterize the scene at most once per pass and re-wrap the
    // image per request; only replicant SnapshotView captures (and chrome
    // planes) are produced fresh each time.
    NSMutableArray<RNSharedElementContent*>* contents =
      [[NSMutableArray alloc] initWithCapacity:_contentRequests.count];
    RNSharedElementContent* sharedImageContent = nil;
    for (NSUInteger index = 0; index < _contentRequests.count; index++) {
      RNSharedElementContent* capturedContent;
      if (sharedImageContent != nil) {
        capturedContent = [[RNSharedElementContent alloc]
          initWithData:sharedImageContent.data
          type:RNSharedElementContentTypeSnapshotImage
          insets:sharedImageContent.insets
          includesChrome:sharedImageContent.includesChrome
          opaque:sharedImageContent.opaque];
      } else {
        capturedContent =
          _nodeKey.captureMode == RNSharedElementCaptureModeHierarchy
            ? RNSharedElementCaptureHierarchy(
                view,
                _nodeKey.hierarchyCapturePixelBudget)
            : RNSharedElementCaptureChrome();
        if (capturedContent != nil &&
            capturedContent.type == RNSharedElementContentTypeSnapshotImage) {
          sharedImageContent = capturedContent;
        }
      }
      if (capturedContent == nil || capturedContent.data == nil) {
        return [self updateRetryLoop];
      }
      [contents addObject:capturedContent];
    }

    NSArray<RNSharedElementNodeRequest*>* requests = _contentRequests;
    _contentRequests = nil;
    [self updateRetryLoop];
    [requests enumerateObjectsUsingBlock:^(
      RNSharedElementNodeRequest *request,
      NSUInteger index,
      BOOL *stop
    ) {
      (void)stop;
      id<RNSharedElementDelegate> delegate = request.delegate;
      if (!request.isCancelled && delegate != nil && request.token != nil) {
        [delegate
          didLoadContent:contents[index]
          node:self
          request:request];
      }
      request.cancelled = YES;
    }];
    return;
  }

  RNSharedElementContent* content;
  if ([RNSharedElementContent isKindOfImageView:contentView] &&
      RNSharedElementCanUseRawImage(
        view,
        [RNSharedElementContent imageViewFromView:contentView],
        _styleConfig)) {
    UIImageView* imageView = [RNSharedElementContent imageViewFromView:contentView];
    UIImage* image = imageView.image;
    UIEdgeInsets imageInsets = UIEdgeInsetsZero;
    if (contentView != view) {
      CGRect imageFrame = [contentView.superview convertRect:frame toView:view];
      imageInsets.left = imageFrame.origin.x;
      imageInsets.top = imageFrame.origin.y;
      imageInsets.right = bounds.size.width - CGRectGetMaxX(imageFrame);
      imageInsets.bottom = bounds.size.height - CGRectGetMaxY(imageFrame);
    }
    content = [[RNSharedElementContent alloc]initWithData:image type:RNSharedElementContentTypeRawImage insets:imageInsets];
  }
  else if (RNSharedElementIsReactContainer(view) &&
           !view.subviews.count && !view.layer.sublayers.count) {
    // Style-only dummy: ONLY when the layer tree is empty too. Fabric renders
    // some children (e.g. text) as sublayers rather than subviews, so a
    // subviews-only check misroutes content-bearing views here and they fly
    // as blank styled rects.
    UIView* dummyView = [[UIView alloc]init];
    content = [[RNSharedElementContent alloc]initWithData:dummyView type:RNSharedElementContentTypeSnapshotView insets:UIEdgeInsetsZero];
  }
  else {
    // Render the view hierarchy to a bitmap instead of using
    // snapshotViewAfterScreenUpdates: — replicant views proved unreliable under
    // Fabric (empty clones for views with children), they can't be re-rendered
    // at other sizes without blurring, and move-mode can't blend two of them.
    // A bitmap participates in the existing image pipeline, so resize modes can
    // scale it while move-mode preserves the semantic start content.
    //
    // Capture an immutable raster without modifying the live source. For a
    // composite container, render its child layers in parent coordinates and
    // leave the container's background/border/radius to the native interpolated
    // style layer. Leaf content has no separable child hierarchy, so its full
    // model layer remains the fidelity-preserving fallback and declares that
    // its chrome is already baked into the bitmap.
    CALayer* layer = view.layer;
    BOOL capturesChildLayers = RNSharedElementCanCaptureChildLayers(view);
    if (!capturesChildLayers && RNSharedElementIsReactContainer(view) &&
        (view.subviews.count > 0 || layer.sublayers.count > 0)) {
      // A Fabric container that cannot separate its child layers may also not
      // replay them through renderInContext: the committed model tree under it
      // can be missing descendant content entirely (observed: a chromed card
      // whose capture came back as bare background + border). The guarded
      // hierarchy draw renders what is actually on screen, detects a flat
      // draw via the interior-variation check, and itself falls back to the
      // model-layer walk — so the worst case is exactly this branch's output.
      content = RNSharedElementCaptureHierarchy(
        view,
        (NSInteger)RNSE_MAX_CAPTURE_PIXELS
      );
    } else {
    UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    // Four million ARGB pixels is a 16 MiB immutable endpoint. Preserve native
    // scale for normal phone surfaces, but bound oversized tablets/custom views
    // instead of allowing one capture to allocate unbounded bitmap memory.
    // Small endpoints get growth headroom so magnified flights stay crisp.
    format.scale = RNSharedElementSnapshotCaptureScale(bounds, format.scale);
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithBounds:bounds format:format];
    UIImage* image = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
      if (capturesChildLayers) {
        RNSharedElementRenderChildLayers(view, rendererContext.CGContext);
      } else {
        // renderInContext: draws the CALayer model tree synchronously (text
        // glyphs and private layers included) with no render-server round-trip.
        // drawViewHierarchyInRect:NO returns blank images for Fabric component
        // views (and :YES causes on-screen artifacts — original upstream note).
        RNSharedElementRenderLayerWithoutRootOpacity(
          layer,
          rendererContext.CGContext
        );
      }
    }];

    content = [[RNSharedElementContent alloc]
      initWithData:image
      type:RNSharedElementContentTypeSnapshotImage
      insets:UIEdgeInsetsZero
      includesChrome:!capturesChildLayers
      opaque:!capturesChildLayers && RNSharedElementHasOpaqueFill(view)];
    }
  }

  // If the content could not be obtained, then try again later
  if (content == nil || content.data == nil) {
    return [self updateRetryLoop];
  }
  // NSLog(@"Content fetched: %@, size: %@", content, NSStringFromCGSize(bounds.size));
  
  NSArray<RNSharedElementNodeRequest*>* requests = _contentRequests;
  _contentRequests = nil;
  [self updateRetryLoop];
  for (RNSharedElementNodeRequest* request in requests) {
    id<RNSharedElementDelegate> delegate = request.delegate;
    if (!request.isCancelled && delegate != nil && request.token != nil) {
      [delegate didLoadContent:content node:self request:request];
    }
    request.cancelled = YES;
  }
}

- (RNSharedElementNodeRequest*)requestStyle:(id<RNSharedElementDelegate>)delegate
                                      token:(id)token
{
  if (_styleRequests == nil) _styleRequests = [[NSMutableArray alloc]init];
  RNSharedElementNodeRequest* request = [RNSharedElementNodeRequest new];
  request.delegate = delegate;
  request.token = token;
  [_styleRequests addObject:request];
  
  [self updateStyle];
  return request;
}

- (void) updateStyle
{
  // Bail before resolving when no style request is pending, so an idle
  // bounds/frame KVO callback doesn't trigger a resolve walk + alloc.
  if (_styleRequests == nil) return;
  if (![self isExactSourceAttached]) return [self updateRetryLoop];
  [self updateResolvedSource:YES];
  RNSharedElementNodeResolvedSource* resolvedSource = _resolvedSource;
  UIView* view = resolvedSource.view;
  UIView* contentView = resolvedSource.contentView;
  if (view == nil) return [self updateRetryLoop];
  
  // If the window could not be obtained, then try again later
  if (view.window == nil) {
    return [self updateRetryLoop];
  }
  
  // Get absolute layout
  CGRect layout = [view convertRect:view.bounds toView:nil];
  if (CGRectIsEmpty(layout)) return;
  
  // Create style
  RNSharedElementStyle* style = [[RNSharedElementStyle alloc]
    initWithView:view
    styleConfig:_styleConfig];
  if ([view respondsToSelector:@selector(rnse_requestedOpacity)]) {
    style.opacity =
      [(id<RNSharedElementVisibilityLeasing>)view rnse_requestedOpacity];
  } else if (view == _leasedView) {
    style.opacity = _leasedViewOpacity;
  }
  style.layout = layout;
  if ([RNSharedElementContent isKindOfImageView:contentView]) {
    UIImageView* imageView = [RNSharedElementContent imageViewFromView:contentView];
    style.contentMode = imageView.contentMode;
  }
  /* NSLog(@"Style fetched, window: %@, alpha: %f, hidden: %@, parent: %@, layout: %@, realSize: %@, opacity: %lf, transform: %@, borderWidth: %lf, contentMode: %ld", view.window, view.alpha, @(view.hidden), @(_isParent), NSStringFromCGRect(layout), NSStringFromCGSize(style.size), style.opacity, [RNSharedElementStyle stringFromTransform:style.transform], style.borderWidth, style.contentMode); */
  
  NSArray<RNSharedElementNodeRequest*>* requests = _styleRequests;
  _styleRequests = nil;
  [self updateRetryLoop];
  for (RNSharedElementNodeRequest* request in requests) {
    id<RNSharedElementDelegate> delegate = request.delegate;
    if (!request.isCancelled && delegate != nil && request.token != nil) {
      [delegate didLoadStyle:style node:self request:request];
    }
    request.cancelled = YES;
  }
}

- (void)cancelRequest:(RNSharedElementNodeRequest*)request
{
  if (request == nil) return;
  request.cancelled = YES;
  [_styleRequests removeObjectIdenticalTo:request];
  [_contentRequests removeObjectIdenticalTo:request];
  if (_styleRequests.count == 0) _styleRequests = nil;
  if (_contentRequests.count == 0) _contentRequests = nil;
  // Nil-ing out the now-empty arrays lets updateRetryLoop tear down the
  // CADisplayLink after a cancel/unmount instead of firing idle frames forever.
  [self updateRetryLoop];
}

- (void)updateRetryLoop
{
  BOOL shouldRun = _styleRequests != nil || _contentRequests != nil;
  if (shouldRun && _displayLink == nil) {
    _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onDisplayLinkUpdate:)];
    [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
  } else if (!shouldRun && _displayLink != nil) {
    [_displayLink removeFromRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    _displayLink = nil;
  }
}

- (void)onDisplayLinkUpdate:(CADisplayLink *)sender
{
  // NSLog(@"onDisplayLinkUpdate");
  if (_styleRequests != nil) [self updateStyle];
  if (_contentRequests != nil) [self updateContent];
}

@end
