//
//  RNSharedElementTransition.m
//  react-native-shared-element
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreImage/CoreImage.h>
#import <float.h>
#import <React/RCTDefines.h>
#import <React/UIView+React.h>
#import "RNSharedElementTransition.h"
#import "RNSharedElementTransitionGeometry.h"
#import "RNSharedElementTransitionItem.h"
#import "RNSharedElementTransitionMath.h"

#define ITEM_START_ANCESTOR 0
#define ITEM_END_ANCESTOR 1
#define ITEM_START 2
#define ITEM_END 3
#define RNSE_CAPTURE_TIMEOUT_SECONDS 1.25

#define RNSE_ASSERT_GEOMETRY_ENUM(NATIVE_VALUE, GEOMETRY_VALUE) \
  _Static_assert((NSInteger)NATIVE_VALUE == (NSInteger)GEOMETRY_VALUE, \
                 "native and pure geometry enum values must stay in sync")

RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementResizeAuto, RNSharedElementGeometryResizeAuto);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementResizeStretch, RNSharedElementGeometryResizeStretch);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementResizeClip, RNSharedElementGeometryResizeClip);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementResizeNone, RNSharedElementGeometryResizeNone);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignAuto, RNSharedElementGeometryAlignAuto);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignLeftTop, RNSharedElementGeometryAlignLeftTop);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignLeftCenter, RNSharedElementGeometryAlignLeftCenter);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignLeftBottom, RNSharedElementGeometryAlignLeftBottom);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignRightTop, RNSharedElementGeometryAlignRightTop);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignRightCenter, RNSharedElementGeometryAlignRightCenter);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignRightBottom, RNSharedElementGeometryAlignRightBottom);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignCenterTop, RNSharedElementGeometryAlignCenterTop);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignCenterCenter, RNSharedElementGeometryAlignCenterCenter);
RNSE_ASSERT_GEOMETRY_ENUM(RNSharedElementAlignCenterBottom, RNSharedElementGeometryAlignCenterBottom);

#undef RNSE_ASSERT_GEOMETRY_ENUM

#ifdef DEBUG
#define DebugLog(...) NSLog(__VA_ARGS__)
#else
#define DebugLog(...) (void)0
#endif

static RNSharedElementGeometryContentEndpoints RNSharedElementContentEndpoints(
  CGRect startNaturalLayout,
  BOOL hasStartNaturalLayout,
  CGRect endNaturalLayout,
  BOOL hasEndNaturalLayout,
  CGSize startContainerSize,
  CGSize endContainerSize)
{
  CGSize startSize = hasStartNaturalLayout
    ? startNaturalLayout.size
    : (hasEndNaturalLayout ? endNaturalLayout.size : startContainerSize);
  CGSize endSize = hasEndNaturalLayout
    ? endNaturalLayout.size
    : (hasStartNaturalLayout ? startNaturalLayout.size : endContainerSize);
  RNSharedElementGeometryContentEndpoints endpoints = {
    .startSize = startSize,
    .endSize = endSize
  };
  return endpoints;
}

static CGFloat RNSharedElementShadowPlaneOpacity(
  RNSharedElementAnimation animation,
  CGFloat position)
{
  if (animation == RNSharedElementAnimationFadeIn) return position;
  if (animation == RNSharedElementAnimationFadeOut) return 1.0f - position;
  return 1.0f;
}

static BOOL RNSharedElementMoveUsesEndContent(
  RNSharedElementAnimation animation,
  RNSharedElementMoveContent moveContent,
  BOOL startConfigured,
  BOOL endConfigured)
{
  return animation == RNSharedElementAnimationMove &&
    RNSharedElementEndpointRequiresContent(
      YES,
      moveContent == RNSharedElementMoveContentEnd,
      startConfigured,
      endConfigured,
      YES
    );
}

// Endpoint geometry resolved into overlay coordinates. Every field depends
// only on flight-constant inputs: the four captured item styles/contents, the
// superview bounds, and the session's visible-ancestor pick. Progress ticks
// only interpolate between these values; they never recompute them.
typedef struct {
  // Safety-net cache key, checked on every tick. The style/content fields are
  // compared as raw pointers: endpoint styles and contents are immutable value
  // holders that are REPLACED (never mutated in place) whenever a capture
  // refreshes. Explicit invalidation (didLoadStyle, didLoadContent, setNode,
  // session/config changes, host bounds changes) remains the primary
  // mechanism; this pointer key additionally catches any missed path except an
  // exact same-address realloc, which the explicit calls cover.
  CGRect superviewBounds;
  void* startStyle;
  void* endStyle;
  void* startContent;
  void* endContent;
  void* startAncestorStyle;
  void* endAncestorStyle;
  int visibleAncestorIndex;

  CGRect startLayout;
  CGRect startVisibleLayout;
  CGRect startContentLayout;
  UIEdgeInsets startClipInsets;
  CGRect endLayout;
  CGRect endVisibleLayout;
  CGRect endContentLayout;
  UIEdgeInsets endClipInsets;
  CGRect effectiveStartLayout;
  CGRect effectiveEndLayout;
  RNSharedElementGeometryContentEndpoints startContentEndpoints;
  RNSharedElementGeometryContentEndpoints endContentEndpoints;
  // Raw (unbounded-rect) endpoint corner radii; constant per captured style,
  // hoisting two per-frame radiiForBounds evaluations out of the hot path.
  RCTCornerRadii startCornerRadii;
  RCTCornerRadii endCornerRadii;
} RNSharedElementEndpointGeometry;

@interface RNSharedElementTransition ()
- (void)setNode:(RNSharedElementNode*)node forItemAtIndex:(NSUInteger)index;
- (void)invalidateEndpointGeometry;
- (void)reloadContentRenderers;
- (void)requestStylesAndContent;
- (void)cancelRequestsForItemAtIndex:(NSUInteger)index;
- (void)cancelContentRequestForItemAtIndex:(NSUInteger)index;
- (void)cancelPendingRequests;
- (void)cancelCaptureTimer;
- (void)cancelCaptureTracking;
- (void)updateCaptureDeadlines;
- (BOOL)isSessionReady;
- (void)discardCapturedSession;
- (void)prepareRetainedReactivation;
- (BOOL)isEndpointReadyAtIndex:(NSUInteger)endpointIndex
                 ancestorIndex:(NSUInteger)ancestorIndex;
- (BOOL)endpointRequiresContentAtIndex:(NSUInteger)endpointIndex;
- (void)reconcileContentRequirements;
- (void)contentPolicyDidChange;
@end

@implementation RNSharedElementTransition
{
  NSArray* _items;
  UIView* _outerStyleView;
  UIView* _chromeStyleView;
  UIView* _innerClipView;
  UIView* _borderStyleView;
  UIImageView* _primaryImageView;
  UIImageView* _secondaryImageView;
  RNSharedElementStyle* _interpolatedStyle;
  CALayer* _clipMaskLayer;
  CAShapeLayer* _outerCornerMaskLayer;
  CAShapeLayer* _innerCornerMaskLayer;
  CAShapeLayer* _borderStrokeLayer;
  BOOL _reactFrameSet;
  BOOL _initialLayoutPassCompleted;
  int _initialVisibleAncestorIndex;
  BOOL _startReadyEmitted;
  BOOL _endReadyEmitted;
  BOOL _readyEmitted;
  BOOL _restoredEmitted;
  BOOL _captureDeadlineScheduled;
  BOOL _captureFailureEmitted;
  BOOL _captureRetained;
  BOOL _refreshingRetainedCapture;
  // Whether END's style/content are still awaiting their refreshed values
  // (independent of -isEndpointReadyAtIndex:, which deliberately keeps
  // reporting the item ready throughout a refresh so the twin never blanks).
  // Used only to keep the capture-timeout watchdog armed against a refresh
  // that never lands, not to drive any visible concealment/geometry.
  BOOL _endStyleRefreshPending;
  BOOL _endContentRefreshPending;
  // A retained-capture reactivation that refreshes END (see
  // -prepareRetainedReactivation) starts with stale-but-present content, so
  // -isEndpointReadyAtIndex: reports END ready immediately -- before the
  // refreshed capture is even requested, let alone landed. Concealing END on
  // that immediate readiness would hold its visibility lease for the app's
  // whole `active=true` window (often hundreds of ms, since nothing else
  // prompts the app to end that window early) even when nodePosition never
  // leaves its resting value, i.e. no clone is ever actually flown over it.
  // END's live view is never stale -- it IS the real on-screen view -- so
  // showing it instead of the twin is pixel-identical for as long as
  // nodePosition stays put. -setNodePosition: disarms this the instant real
  // motion begins and resynchronizes concealment before the new geometry
  // composites, so a genuine reactivated flight stays concealed for its
  // entire visible motion exactly as before this flag existed.
  BOOL _endRefreshMotionless;
  CGFloat _endRefreshBaselineNodePosition;
  NSUInteger _captureDeadlineGeneration;
  NSInteger _failedTransitionId;
  BOOL _startNodeConfigured;
  BOOL _endNodeConfigured;
  RNSharedElementNodeRequest* _styleRequests[4];
  RNSharedElementNodeRequest* _contentRequests[4];
  NSTimeInterval _captureDeadlines[4];
  RNSharedElementEndpointGeometry _endpointGeometry;
  BOOL _endpointGeometryValid;
}

- (instancetype)initWithNodeManager:(RNSharedElementNodeManager*)nodeManager
{
  if ((self = [super init])) {
    _items = @[
      [[RNSharedElementTransitionItem alloc]initWithNodeManager:nodeManager name:@"startAncestor" isAncestor:YES],
      [[RNSharedElementTransitionItem alloc]initWithNodeManager:nodeManager name:@"endAncestor" isAncestor:YES],
      [[RNSharedElementTransitionItem alloc]initWithNodeManager:nodeManager name:@"startNode" isAncestor:NO],
      [[RNSharedElementTransitionItem alloc]initWithNodeManager:nodeManager name:@"endNode" isAncestor:NO]
    ];
    _nodePosition = 0.0f;
    _transitionId = 0;
    _active = YES;
    _retainCapture = NO;
    _refreshRetainedEnd = NO;
    _concealStart = YES;
    _concealEnd = YES;
    _animation = RNSharedElementAnimationMove;
    _moveContent = RNSharedElementMoveContentStart;
    _resize = RNSharedElementResizeAuto;
    _align = RNSharedElementAlignAuto;
    _reactFrameSet = NO;
    _initialLayoutPassCompleted = NO;
    _initialVisibleAncestorIndex = -1;
    _captureDeadlineScheduled = NO;
    _startNodeConfigured = NO;
    _endNodeConfigured = NO;
    _captureFailureEmitted = NO;
    _captureRetained = NO;
    _refreshingRetainedCapture = NO;
    _endStyleRefreshPending = NO;
    _endContentRefreshPending = NO;
    _endRefreshMotionless = NO;
    _endRefreshBaselineNodePosition = 0.0f;
    _captureDeadlineGeneration = 0;
    _failedTransitionId = NSNotFound;
    self.userInteractionEnabled = NO;
    // This view spans the transition overlay while only its renderer subviews
    // draw pixels. Mark every container as genuinely transparent so Core
    // Animation never treats untouched regions as opaque (black) tiles.
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    
    _outerStyleView = [[UIImageView alloc]init];
    _outerStyleView.userInteractionEnabled = NO;
    _outerStyleView.opaque = NO;
    _outerStyleView.frame = self.bounds;
    [self addSubview:_outerStyleView];

    _chromeStyleView = [[UIImageView alloc]init];
    _chromeStyleView.userInteractionEnabled = NO;
    _chromeStyleView.opaque = NO;
    _chromeStyleView.frame = _outerStyleView.bounds;
    [_outerStyleView addSubview:_chromeStyleView];
    
    _innerClipView = [[UIImageView alloc]init];
    _innerClipView.userInteractionEnabled = NO;
    _innerClipView.opaque = NO;
    _innerClipView.frame = self.bounds;
    _innerClipView.layer.masksToBounds = YES;
    [_outerStyleView addSubview:_innerClipView];

    // The fill must remain behind endpoint pixels while the border remains in
    // front of full-bleed pixels. Keeping a stable foreground border plane also
    // avoids moving views or allocating layers in the progress hot path.
    _borderStyleView = [[UIImageView alloc]init];
    _borderStyleView.userInteractionEnabled = NO;
    _borderStyleView.opaque = NO;
    _borderStyleView.frame = _outerStyleView.bounds;
    [_outerStyleView addSubview:_borderStyleView];
    
    _primaryImageView = [self createImageView];
    _secondaryImageView = [self createImageView];
    _interpolatedStyle = [[RNSharedElementStyle alloc] init];

    // Single reusable clip mask, created once. Assigned to self.layer.mask only
    // when parent/scrollview clipping is actually needed; only its .frame is
    // mutated per-frame (see -updateStyle). Avoids a per-frame CALayer alloc and,
    // more importantly, the offscreen compositing pass a non-nil mask forces.
    NSDictionary<NSString*, id>* disabledLayerActions = @{
      @"borderColor": [NSNull null],
      @"borderWidth": [NSNull null],
      @"bounds": [NSNull null],
      @"cornerRadius": [NSNull null],
      @"lineCap": [NSNull null],
      @"lineDashPattern": [NSNull null],
      @"lineWidth": [NSNull null],
      @"path": [NSNull null],
      @"position": [NSNull null],
      @"strokeColor": [NSNull null]
    };
    _clipMaskLayer = [[CALayer alloc] init];
    _clipMaskLayer.backgroundColor = [UIColor whiteColor].CGColor;
    _clipMaskLayer.actions = disabledLayerActions;

    // Asymmetric corner masks and the exact foreground border stroke are
    // renderer resources, not style values. Allocate each shape layer once and
    // mutate it without implicit Core Animation actions during progress.
    _outerCornerMaskLayer = [[CAShapeLayer alloc] init];
    _outerCornerMaskLayer.actions = disabledLayerActions;
    _innerCornerMaskLayer = [[CAShapeLayer alloc] init];
    _innerCornerMaskLayer.actions = disabledLayerActions;
    _borderStrokeLayer = [[CAShapeLayer alloc] init];
    _borderStrokeLayer.actions = disabledLayerActions;
    _borderStrokeLayer.fillColor = UIColor.clearColor.CGColor;
    _borderStrokeLayer.lineJoin = kCALineJoinMiter;
    [_borderStyleView.layer addSublayer:_borderStrokeLayer];
  }
  
  return self;
}

- (void)removeFromSuperview
{
  [self cancelCaptureTracking];
  [super removeFromSuperview];
}

- (void)dealloc
{
  [self cancelCaptureTracking];
  for (RNSharedElementTransitionItem* item in _items) {
    item.node = nil;
  }
}

- (UIImageView*) createImageView
{
  UIImageView* imageView = [[UIImageView alloc]init];
  imageView.contentMode = UIViewContentModeScaleToFill;
  imageView.userInteractionEnabled = NO;
  imageView.opaque = NO;
  imageView.frame = self.bounds;
  return imageView;
}

- (void)setStartNode:(RNSharedElementNode *)startNode
{
  [self setNode:startNode forItemAtIndex:ITEM_START];
}

- (void)setEndNode:(RNSharedElementNode *)endNode
{
  [self setNode:endNode forItemAtIndex:ITEM_END];
}

- (void)setStartAncestor:(RNSharedElementNode *)startNodeAncestor
{
  [self setNode:startNodeAncestor forItemAtIndex:ITEM_START_ANCESTOR];
}

- (void)setEndAncestor:(RNSharedElementNode *)endNodeAncestor
{
  [self setNode:endNodeAncestor forItemAtIndex:ITEM_END_ANCESTOR];
}

- (void)setNode:(RNSharedElementNode*)node forItemAtIndex:(NSUInteger)index
{
  RNSharedElementTransitionItem* item = [_items objectAtIndex:index];
  RNSharedElementNode* previousNode = item.node;
  if (previousNode != node && (_captureRetained || _refreshingRetainedCapture)) {
    // Retained pixels are valid only for the complete immutable endpoint set.
    [self discardCapturedSession];
  }
  if (previousNode != node) {
    [self cancelRequestsForItemAtIndex:index];
    _captureDeadlines[index] = 0;
  }

  // The item setter balances the redundant acquire when the pointer is equal,
  // so always forward the assignment before deciding whether state changed.
  item.node = node;
  if (previousNode == node) return;

  _initialVisibleAncestorIndex = -1;
  // Identity replacement resets the item's captured style/content, so every
  // cached endpoint rect derived from them is stale.
  [self invalidateEndpointGeometry];
  [self resetReadiness];
  [self reloadContentRenderers];
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateCaptureDeadlines];
}

- (void)setStartNodeConfigured:(BOOL)startConfigured
             endNodeConfigured:(BOOL)endConfigured
{
  if (_startNodeConfigured == startConfigured &&
      _endNodeConfigured == endConfigured) return;
  if (_captureRetained || _refreshingRetainedCapture) {
    [self discardCapturedSession];
  }
  if (_startNodeConfigured != startConfigured) {
    _captureDeadlines[ITEM_START] = 0;
  }
  if (_endNodeConfigured != endConfigured) {
    _captureDeadlines[ITEM_END] = 0;
  }
  _startNodeConfigured = startConfigured;
  _endNodeConfigured = endConfigured;
  // Configured-flag changes can retire or revive endpoint content (via the
  // content-requirement policy and any session discard above), so cached
  // content-endpoint sizes may no longer describe the surviving contents.
  [self invalidateEndpointGeometry];
  // Fabric applies configured flags before replacing the endpoint slots. Only
  // reconcile requests here; finalization evaluates visibility/lifecycle once
  // the complete endpoint transaction is installed.
  [self resetReadiness];
  [self reconcileContentRequirements];
}

- (void)cancelContentRequestForItemAtIndex:(NSUInteger)index
{
  RNSharedElementTransitionItem* item = [_items objectAtIndex:index];
  [item.node cancelRequest:_contentRequests[index]];
  _contentRequests[index] = nil;
  if (item.node != nil && item.content == nil) item.needsContent = YES;
}

- (BOOL)endpointRequiresContentAtIndex:(NSUInteger)endpointIndex
{
  if (endpointIndex != ITEM_START && endpointIndex != ITEM_END) return NO;
  return RNSharedElementEndpointRequiresContent(
    _animation == RNSharedElementAnimationMove,
    _moveContent == RNSharedElementMoveContentEnd,
    _startNodeConfigured,
    _endNodeConfigured,
    endpointIndex == ITEM_END
  );
}

- (void)reconcileContentRequirements
{
  const NSUInteger endpointIndexes[] = { ITEM_START, ITEM_END };
  for (NSUInteger endpoint = 0; endpoint < 2; endpoint++) {
    NSUInteger itemIndex = endpointIndexes[endpoint];
    RNSharedElementTransitionItem* item = [_items objectAtIndex:itemIndex];
    if ([self endpointRequiresContentAtIndex:itemIndex]) {
      if (item.node != nil &&
          item.content == nil &&
          _contentRequests[itemIndex] == nil) {
        item.needsContent = YES;
      }
    } else {
      [self cancelContentRequestForItemAtIndex:itemIndex];
    }
  }
}

- (void)contentPolicyDidChange
{
  // Animation/moveContent changes alter which endpoint contents are required
  // and therefore which content rects feed the endpoint structs.
  [self invalidateEndpointGeometry];
  [self resetReadiness];
  [self reconcileContentRequirements];
  [self requestStylesAndContent];
  [self reloadContentRenderers];
  [self updateStyle];
  [self updateNodeVisibility];
}

- (void)setNodePosition:(CGFloat)nodePosition
{
  CGFloat sanitizedPosition = (CGFloat)RNSharedElementSanitizeNodePosition((double)nodePosition);
  if (_nodePosition != sanitizedPosition) {
    _nodePosition = sanitizedPosition;
    if (_endRefreshMotionless && sanitizedPosition != _endRefreshBaselineNodePosition) {
      // Real motion just started: disarm the early-reveal deferral and
      // re-run the normal concealment computation BEFORE -updateStyle
      // applies the moved geometry below, so the two land in the same
      // synchronous pass/CATransaction. No composited frame can show the
      // new (moved) geometry with END's live view still uncovered.
      _endRefreshMotionless = NO;
      [self updateNodeVisibility];
    }
    [self updateStyle];
  }
}

- (void)setTransitionId:(NSInteger)transitionId
{
  if (_transitionId == transitionId) return;
  [self cancelCaptureTracking];
  if (_active) [self restoreEndpoints];
  [self discardCapturedSession];
  _transitionId = transitionId;
  // Ancestor visibility is session-local. Recycled Fabric component views can
  // keep the same endpoint objects while their route stacking reverses, so a
  // previous session's compensation owner must never leak into this one.
  _initialVisibleAncestorIndex = -1;
  // The ancestor pick is a cache input; a session change re-picks it.
  [self invalidateEndpointGeometry];
  _failedTransitionId = NSNotFound;
  _captureFailureEmitted = NO;
  _restoredEmitted = NO;
  [self resetReadiness];
  if (_active) {
    _outerStyleView.hidden = NO;
    [self hostDidFinalizeProps];
    [self updateStyle];
    [self updateNodeVisibility];
    [self updateLifecycle];
  }
}

- (void)setRetainCapture:(BOOL)retainCapture
{
  if (_retainCapture == retainCapture) return;
  _retainCapture = retainCapture;
  if (!retainCapture && !_active) [self discardCapturedSession];
}

- (void)setConcealStart:(BOOL)concealStart
{
  if (_concealStart == concealStart) return;
  _concealStart = concealStart;
  [self updateNodeVisibility];
}

- (void)setConcealEnd:(BOOL)concealEnd
{
  if (_concealEnd == concealEnd) return;
  _concealEnd = concealEnd;
  [self updateNodeVisibility];
}

- (void)setActive:(BOOL)active
{
  // A failed capture is terminal for its immutable session. React may still
  // commit the old `active=true` prop before it processes the failure event;
  // do not let that stale commit restart the retry loop and hide content again.
  if (active && _failedTransitionId == _transitionId) return;
  if (_active == active) return;
  _active = active;
  // Activity reactivation starts a new render pass even when a retained
  // descriptor is reused. Re-evaluate which ancestor is currently visible so
  // reverse motion cannot inherit the opening session's transform basis.
  _initialVisibleAncestorIndex = -1;
  // The ancestor pick is a cache input; re-picking requires a recompute.
  [self invalidateEndpointGeometry];
  if (!active) {
    BOOL canRetain = _retainCapture &&
      !_captureFailureEmitted &&
      [self isSessionReady];
    [self cancelCaptureTracking];
    [self restoreEndpoints];
    // Natural end of any refresh window this session was in (canRetain==YES
    // takes the early-return below discardCapturedSession, which would
    // otherwise clear this).
    _endRefreshMotionless = NO;
    if (canRetain) {
      _captureRetained = YES;
      _refreshingRetainedCapture = NO;
    } else {
      [self discardCapturedSession];
    }
    return;
  }

  BOOL reuseRetainedCapture = _retainCapture && _captureRetained;
  _captureFailureEmitted = NO;
  _restoredEmitted = NO;
  [self resetReadiness];
  if (reuseRetainedCapture) {
    [self prepareRetainedReactivation];
  } else {
    [self discardCapturedSession];
  }
  _outerStyleView.hidden = reuseRetainedCapture;
  [self hostDidFinalizeProps];
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

- (void) setAnimation:(RNSharedElementAnimation)animation
{
  [self setAnimation:animation moveContent:_moveContent];
}

- (void)setMoveContent:(RNSharedElementMoveContent)moveContent
{
  [self setAnimation:_animation moveContent:moveContent];
}

- (void)setAnimation:(RNSharedElementAnimation)animation
          moveContent:(RNSharedElementMoveContent)moveContent
{
  if (_animation == animation && _moveContent == moveContent) return;
  _animation = animation;
  _moveContent = moveContent;
  [self contentPolicyDidChange];
}

- (void) setResize:(RNSharedElementResize)resize
{
  if (_resize != resize) {
    _resize = resize;
    [self updateStyle];
  }
}

- (void) setAlign:(RNSharedElementAlign)align
{
  if (_align != align) {
    _align = align;
    [self updateStyle];
  }
}

- (void)updateNodeVisibility
{
  RNSharedElementTransitionItem* startItem = [_items objectAtIndex:ITEM_START];
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  BOOL startReady = [self isEndpointReadyAtIndex:ITEM_START
                                    ancestorIndex:ITEM_START_ANCESTOR];
  BOOL endReady = [self isEndpointReadyAtIndex:ITEM_END
                                  ancestorIndex:ITEM_END_ANCESTOR];
  BOOL rendererReady = _refreshingRetainedCapture
    ? [self isSessionReady]
    : startReady || (!_startNodeConfigured && endReady);
  // The selected MOVE owner is never substituted while its pixels are pending.
  // A one-sided transition selects its sole endpoint through the same policy.
  BOOL selectedContentReady = _animation != RNSharedElementAnimationMove ||
    ([self endpointRequiresContentAtIndex:ITEM_START]
      ? startReady
      : ([self endpointRequiresContentAtIndex:ITEM_END] ? endReady : NO));
  rendererReady = rendererReady && selectedContentReady;
  _outerStyleView.hidden = !_active || !rendererReady;
  for (RNSharedElementTransitionItem* item in _items) {
    // Once source capture is immutable, keep the source leased and its clone
    // visible while a newly-mounted destination finishes capture. Releasing
    // both during that short gap is the source of the classic one-frame flash.
    BOOL endpointReady = item == startItem
      ? startReady
      : (item == endItem && endReady);
    BOOL hidden = _active && rendererReady && endpointReady;
    if (item == startItem && !_concealStart) hidden = NO;
    if (item == endItem && !_concealEnd) hidden = NO;
    // See _endRefreshMotionless's declaration: a retained refresh that
    // hasn't moved off its resting nodePosition yet has nothing for a clone
    // to visibly occupy, so END's real (never-stale) live view stands in for
    // the twin instead of paying a multi-frame concealment window for no
    // visible benefit.
    if (item == endItem && _endRefreshMotionless) hidden = NO;
    if (hidden && (_animation == RNSharedElementAnimationFadeIn) && [item.name isEqualToString:@"startNode"]) hidden = NO;
    if (hidden && (_animation == RNSharedElementAnimationFadeOut) && [item.name isEqualToString:@"endNode"]) hidden = NO;
    item.hidden = hidden;
  }
}

- (BOOL)isSessionReady
{
  BOOL startReady = [self isEndpointReadyAtIndex:ITEM_START
                                    ancestorIndex:ITEM_START_ANCESTOR];
  BOOL endReady = [self isEndpointReadyAtIndex:ITEM_END
                                  ancestorIndex:ITEM_END_ANCESTOR];
  return (_startNodeConfigured || _endNodeConfigured) &&
    (!_startNodeConfigured || startReady) &&
    (!_endNodeConfigured || endReady);
}

- (void)discardCapturedSession
{
  _captureRetained = NO;
  _refreshingRetainedCapture = NO;
  _endStyleRefreshPending = NO;
  _endContentRefreshPending = NO;
  _endRefreshMotionless = NO;
  // restartSession drops every item's captured style/content without passing
  // through didLoadStyle/didLoadContent, so invalidate here explicitly.
  [self invalidateEndpointGeometry];
  for (RNSharedElementTransitionItem* item in _items) [item restartSession];
  [self reloadContentRenderers];
}

- (void)prepareRetainedReactivation
{
  _captureRetained = NO;
  _refreshingRetainedCapture = YES;
  // A refreshed END (and its ancestor) restarts capture below; even when no
  // refresh happens the reactivated session re-picks its visible ancestor.
  [self invalidateEndpointGeometry];
  // START is the pinned visual origin and is never refreshed: native-stack can
  // keep its host attached while moving or mutating the underlying route. END
  // refresh is explicit, and only an attached END invalidates its descriptor.
  //
  // -beginRetainedRefresh (not -restartSession) leaves END's last captured
  // style/content in place: -isEndpointReadyAtIndex: keeps reporting it ready
  // on the stale values, so neither the twin (still painting the old pixels)
  // nor the live view (still under its existing lease, untouched) changes
  // until the refreshed values land atomically in didLoadStyle:/didLoadContent:.
  // Nulling them here, like a full restart does, is exactly what used to make
  // the whole session (including the untouched START endpoint) briefly read as
  // not-ready and pop every concealed live view back into view.
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  BOOL refreshingEnd =
    _refreshRetainedEnd && [endItem refreshForRetainedReactivation];
  _endStyleRefreshPending = refreshingEnd;
  _endContentRefreshPending =
    refreshingEnd && [self endpointRequiresContentAtIndex:ITEM_END];
  // Armed only for an actual refresh: with nothing to refresh, END's
  // captured style/content are already current, so the existing immediate
  // concealment is already the minimal correct window -- there is no
  // artificially extended lease to defer here. See _endRefreshMotionless.
  _endRefreshMotionless = refreshingEnd;
  _endRefreshBaselineNodePosition = _nodePosition;
  if (refreshingEnd) {
    RNSharedElementTransitionItem* endAncestor =
      [_items objectAtIndex:ITEM_END_ANCESTOR];
    [endAncestor beginRetainedRefresh];
  }
  [self reloadContentRenderers];
}

- (BOOL)isEndpointReadyAtIndex:(NSUInteger)endpointIndex
                 ancestorIndex:(NSUInteger)ancestorIndex
{
  RNSharedElementTransitionItem* endpoint = [_items objectAtIndex:endpointIndex];
  RNSharedElementTransitionItem* ancestor = [_items objectAtIndex:ancestorIndex];
  BOOL configured = endpointIndex == ITEM_START
    ? _startNodeConfigured
    : _endNodeConfigured;
  return configured &&
    endpoint.node != nil &&
    endpoint.style != nil &&
    (![self endpointRequiresContentAtIndex:endpointIndex] ||
     endpoint.content != nil) &&
    (ancestor.node == nil || ancestor.style != nil);
}

- (void)resetReadiness
{
  _startReadyEmitted = NO;
  _endReadyEmitted = NO;
  _readyEmitted = NO;
}

- (void)updateLifecycle
{
  if (!_active || !_initialLayoutPassCompleted) {
    [self cancelCaptureTimer];
    return;
  }
  BOOL startReady = [self isEndpointReadyAtIndex:ITEM_START
                                    ancestorIndex:ITEM_START_ANCESTOR];
  BOOL endReady = [self isEndpointReadyAtIndex:ITEM_END
                                  ancestorIndex:ITEM_END_ANCESTOR];
  BOOL startPresent = _startNodeConfigured;
  BOOL endPresent = _endNodeConfigured;
  BOOL endpointsReady = (startPresent || endPresent) &&
    (!startPresent || startReady) &&
    (!endPresent || endReady);

  if (startReady && !_startReadyEmitted) {
    _startReadyEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"start-ready", @"");
  }
  if (endReady && !_endReadyEmitted) {
    _endReadyEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"end-ready", @"");
  }
  if (endpointsReady && !_readyEmitted) {
    _readyEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"ready", @"");
  }
  [self updateCaptureDeadlines];
}

- (void)cancelRequestsForItemAtIndex:(NSUInteger)index
{
  RNSharedElementTransitionItem* item = [_items objectAtIndex:index];
  [item.node cancelRequest:_styleRequests[index]];
  [item.node cancelRequest:_contentRequests[index]];
  _styleRequests[index] = nil;
  _contentRequests[index] = nil;
}

- (void)cancelPendingRequests
{
  for (NSUInteger index = 0; index < _items.count; index++) {
    [self cancelRequestsForItemAtIndex:index];
  }
}

- (void)cancelCaptureTimer
{
  _captureDeadlineScheduled = NO;
  _captureDeadlineGeneration++;
}

- (void)cancelCaptureTracking
{
  [self cancelCaptureTimer];
  [self cancelPendingRequests];
  for (NSUInteger index = 0; index < _items.count; index++) {
    _captureDeadlines[index] = 0;
  }
}

- (void)updateCaptureDeadlines
{
  [self cancelCaptureTimer];
  if (!_active || !_initialLayoutPassCompleted || _captureFailureEmitted) return;

  NSTimeInterval now = CACurrentMediaTime();
  NSTimeInterval earliestDeadline = DBL_MAX;
  const NSUInteger endpointIndexes[] = { ITEM_START, ITEM_END };
  const NSUInteger ancestorIndexes[] = { ITEM_START_ANCESTOR, ITEM_END_ANCESTOR };
  const BOOL configured[] = { _startNodeConfigured, _endNodeConfigured };

  for (NSUInteger endpoint = 0; endpoint < 2; endpoint++) {
    NSUInteger itemIndex = endpointIndexes[endpoint];
    // -isEndpointReadyAtIndex: deliberately keeps reporting END ready on its
    // stale style/content for the whole refresh window (see
    // -prepareRetainedReactivation), so it alone can no longer detect a
    // refresh that never lands. The pending flags close that gap without
    // touching what's actually displayed.
    BOOL refreshPending = itemIndex == ITEM_END &&
      (_endStyleRefreshPending || _endContentRefreshPending);
    if (!configured[endpoint] ||
        ([self isEndpointReadyAtIndex:itemIndex
                        ancestorIndex:ancestorIndexes[endpoint]] &&
         !refreshPending)) {
      _captureDeadlines[itemIndex] = 0;
      continue;
    }

    if (_captureDeadlines[itemIndex] == 0) {
      _captureDeadlines[itemIndex] = now + RNSE_CAPTURE_TIMEOUT_SECONDS;
    }
    if (_captureDeadlines[itemIndex] <= now) {
      NSString* reason = endpoint == 0
        ? @"start-capture-timeout"
        : @"end-capture-timeout";
      _captureFailureEmitted = YES;
      _failedTransitionId = _transitionId;
      if (_onLifecycle) _onLifecycle(@"capture-failed", reason);
      self.active = NO;
      return;
    }
    earliestDeadline = MIN(earliestDeadline, _captureDeadlines[itemIndex]);
  }

  if (earliestDeadline == DBL_MAX) return;

  _captureDeadlineScheduled = YES;
  NSUInteger generation = ++_captureDeadlineGeneration;
  NSTimeInterval delay = MAX(0.001, earliestDeadline - now);
  __weak RNSharedElementTransition* weakSelf = self;
  dispatch_after(
    dispatch_time(DISPATCH_TIME_NOW,
                  (int64_t)(delay * NSEC_PER_SEC)),
    dispatch_get_main_queue(),
    ^{
      RNSharedElementTransition* strongSelf = weakSelf;
      if (strongSelf == nil ||
          !strongSelf->_captureDeadlineScheduled ||
          generation != strongSelf->_captureDeadlineGeneration ||
          !strongSelf->_active) return;

      strongSelf->_captureDeadlineScheduled = NO;
      [strongSelf updateCaptureDeadlines];
    });
}

- (void)restoreEndpoints
{
  for (RNSharedElementTransitionItem* item in _items) item.hidden = NO;
  [self reloadContentRenderers];
  _outerStyleView.hidden = YES;
  if (!_restoredEmitted) {
    _restoredEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"restored", @"");
  }
}

- (void) hostDidFinalizeProps
{
  [self requestStylesAndContent];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

- (void)requestStylesAndContent
{
  if (!_active || !_initialLayoutPassCompleted) return;
  for (NSUInteger index = 0; index < _items.count; index++) {
    RNSharedElementTransitionItem* item = [_items objectAtIndex:index];
    if (item.needsLayout) {
      item.needsLayout = NO;
      // Compared by identity, not nil-ness: a retained refresh (see
      // -beginRetainedRefresh) leaves the item's PREVIOUS style in place while
      // its request is outstanding, so a plain `== nil` check could no longer
      // tell "already resolved synchronously inside requestStyle:" apart from
      // "still pending" -- and would drop the request's cancellation handle.
      // Identity still catches the synchronous case: didLoadStyle: always
      // assigns a freshly-allocated RNSharedElementStyle.
      RNSharedElementStyle* previousStyle = item.style;
      RNSharedElementNode* requestedNode = item.node;
      RNSharedElementNodeRequest* request =
        [requestedNode requestStyle:self token:item];
      if (item.style == previousStyle && item.node == requestedNode) {
        _styleRequests[index] = request;
      }
    }
    // Nodes can be assigned AFTER the one-time initial-layout content fetch in
    // -hostBoundsDidChange: (under Fabric the source view often mounts a frame
    // later than the transition, so the node resolves on a subsequent
    // updateProps). Without this, late nodes get their style but never their
    // content, and the flying clone renders blank. Mirror the initial-pass block.
    if (item.needsContent && [self endpointRequiresContentAtIndex:index]) {
      item.needsContent = NO;
      // Same identity-vs-nil reasoning as the style request above.
      RNSharedElementContent* previousContent = item.content;
      RNSharedElementNode* requestedNode = item.node;
      RNSharedElementNodeRequest* request =
        [requestedNode requestContent:self token:item];
      if (item.content == previousContent && item.node == requestedNode) {
        _contentRequests[index] = request;
      }
    }
  }
}

- (void)updateViewWithImage:(UIImageView*)view image:(UIImage *)image
{
  if (!image) {
    view.image = nil;
    return;
  }
  
  // Apply trilinear filtering to smooth out mis-sized images
  view.layer.minificationFilter = kCAFilterTrilinear;
  view.layer.magnificationFilter = kCAFilterTrilinear;
  
  // NSLog(@"updateWithImage: %@", NSStringFromCGRect(self.frame));
  view.image = image;
}

- (void)reloadContentRenderers
{
  // Snapshot views and image views are renderer state, not endpoint state.
  // Remove/reset all of them before rebinding the currently valid endpoint
  // content so a recycled transition view cannot flash a previous session.
  for (UIView* contentView in [_innerClipView.subviews copy]) {
    contentView.layer.opacity = 1.0f;
    [contentView removeFromSuperview];
  }

  [self updateViewWithImage:_primaryImageView image:nil];
  [self updateViewWithImage:_secondaryImageView image:nil];
  _primaryImageView.layer.opacity = 1.0f;
  _secondaryImageView.layer.opacity = 1.0f;
  _primaryImageView.frame = CGRectZero;
  _secondaryImageView.frame = CGRectZero;

  RNSharedElementTransitionItem* startItem = [_items objectAtIndex:ITEM_START];
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  RNSharedElementContent* startContent = startItem.content;
  RNSharedElementContent* endContent = endItem.content;
  // MOVE defaults to semantic START identity. Reverse coordinators may
  // explicitly select a freshly-captured END while retaining the same START ->
  // END geometry; a one-sided transition still falls back to its sole content.
  BOOL moveUsesEndContent = RNSharedElementMoveUsesEndContent(
    _animation,
    _moveContent,
    _startNodeConfigured,
    _endNodeConfigured
  );
  RNSharedElementContent* primaryContent =
    moveUsesEndContent ? endContent : startContent;

  if ((primaryContent.type == RNSharedElementContentTypeSnapshotImage) ||
      (primaryContent.type == RNSharedElementContentTypeRawImage)) {
    [self updateViewWithImage:_primaryImageView image:(UIImage*)primaryContent.data];
  }

  // MOVE renders its explicit immutable pixel owner for the full flight. Other
  // modes render both endpoints and therefore need the secondary image.
  if (_animation != RNSharedElementAnimationMove &&
      ((endContent.type == RNSharedElementContentTypeSnapshotImage) ||
       (endContent.type == RNSharedElementContentTypeRawImage))) {
    [self updateViewWithImage:_secondaryImageView image:(UIImage*)endContent.data];
  }
}

- (void)didLoadContent:(RNSharedElementContent*)content
                  node:(RNSharedElementNode*)node
               request:(RNSharedElementNodeRequest*)request
{
  // NSLog(@"didLoadContent: %@", content);
  RNSharedElementTransitionItem* item = request.token;
  NSUInteger index = [_items indexOfObjectIdenticalTo:item];
  if (index == NSNotFound || item.isAncestor || item.node != node) return;
  RNSharedElementNodeRequest* pendingRequest = _contentRequests[index];
  if (pendingRequest != nil && pendingRequest != request) return;
  if (pendingRequest == request) _contentRequests[index] = nil;
  if (index == ITEM_END) _endContentRefreshPending = NO;
  if (![self endpointRequiresContentAtIndex:index]) {
    item.needsContent = item.node != nil && item.content == nil;
    return;
  }
  item.content = content;
  // Content natural sizes feed the cached content-endpoint structs.
  [self invalidateEndpointGeometry];

  [self reloadContentRenderers];
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

- (void)didLoadStyle:(RNSharedElementStyle*)style
                node:(RNSharedElementNode*)node
             request:(RNSharedElementNodeRequest*)request
{
  // NSLog(@"didLoadStyle: %@", NSStringFromCGRect(style.layout));
  RNSharedElementTransitionItem* item = request.token;
  NSUInteger index = [_items indexOfObjectIdenticalTo:item];
  if (index == NSNotFound || item.node != node) return;
  RNSharedElementNodeRequest* pendingRequest = _styleRequests[index];
  if (pendingRequest != nil && pendingRequest != request) return;
  if (pendingRequest == request) _styleRequests[index] = nil;
  if (index == ITEM_END) _endStyleRefreshPending = NO;
  item.style = style;
  // Both endpoint layouts AND ancestor styles (transform compensation and the
  // visible-ancestor pick) are cache inputs, so an ancestor style refresh
  // invalidates exactly like an endpoint style refresh.
  [self invalidateEndpointGeometry];

  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

- (CGRect)normalizeLayout:(CGRect)layout
  compensateForTransforms:(BOOL)compensateForTransforms
                 ancestor:(RNSharedElementTransitionItem*)ancestor
            otherAncestor:(RNSharedElementTransitionItem*)otherAncestor

{
  // Compensate for any transforms that have been applied to the scene by the
  // navigator. For instance, a navigator may translate the scene to the right,
  // outside of the screen, in order to show it using a slide animation.
  // In such a case, remove that transform in order to obtain the "real"
  // size and position on the screen.
  if (compensateForTransforms && (ancestor.style != nil)) {
    
    // Calculate "real" size and position of the ancestor (undo its transform)
    RNSharedElementStyle* ancestorStyle = ancestor.style;
    RNSharedElementStyle* otherAncestorStyle = otherAncestor ? otherAncestor.style : nil;
    CATransform3D transform = otherAncestorStyle ? CATransform3DConcat(ancestorStyle.transform, CATransform3DInvert(otherAncestorStyle.transform)) : ancestorStyle.transform;
    CGRect ancestorLayout = ancestorStyle.layout;
    CGRect normalizedAncestorLayout = ancestorLayout;
    if (CATransform3DIsAffine(transform)) {
      CGAffineTransform affineTransform = CATransform3DGetAffineTransform(CATransform3DInvert(transform));
      // Apply the transform on the center
      normalizedAncestorLayout.origin = CGPointMake((ancestorLayout.size.width / -2.0), (ancestorLayout.size.height / -2.0));
      CGPoint diff = CGPointMake(ancestorLayout.origin.x - normalizedAncestorLayout.origin.x, ancestorLayout.origin.y - normalizedAncestorLayout.origin.y);
      normalizedAncestorLayout = CGRectApplyAffineTransform(normalizedAncestorLayout, affineTransform);
      // Undo centering
      normalizedAncestorLayout.origin = CGPointMake(normalizedAncestorLayout.origin.x + diff.x,normalizedAncestorLayout.origin.y + diff.y);
    } else {
      // Fallback, supports only translation
      normalizedAncestorLayout.origin.x -= transform.m41;
      normalizedAncestorLayout.origin.y -= transform.m42;
    }
    
    // Calculate size and position of element within the normalized ancestor
    CGFloat scaleX = normalizedAncestorLayout.size.width / ancestorLayout.size.width;
    CGFloat scaleY = normalizedAncestorLayout.size.height / ancestorLayout.size.height;
    layout = CGRectMake(
      ((layout.origin.x - ancestorLayout.origin.x) * scaleX) + normalizedAncestorLayout.origin.x,
      ((layout.origin.y - ancestorLayout.origin.y) * scaleY) + normalizedAncestorLayout.origin.y,
      layout.size.width * scaleX,
      layout.size.height * scaleY
    );
  }
  
  // Convert to render overlay coordinates
  return [self.superview convertRect:layout fromView:nil];
}

- (CGFloat) getAncestorVisibility:(RNSharedElementStyle*)ancestorStyle
{
  CGRect intersection = CGRectIntersection(self.superview.bounds, [self.superview convertRect:ancestorStyle.layout fromView:nil]);
  if (CGRectIsNull(intersection)) return 0;
  CGFloat superVolume = self.superview.bounds.size.width * self.superview.bounds.size.height;
  CGFloat intersectionVolume = intersection.size.width * intersection.size.height;
  CGFloat ancestorVolume = ancestorStyle.layout.size.width * ancestorStyle.layout.size.height;
  return (intersectionVolume / superVolume) * (intersectionVolume / ancestorVolume);
}

- (CGRect) getInterpolatedLayout:(CGRect)layout1 layout2:(CGRect)layout2 position:(CGFloat) position
{
  return CGRectMake(
                    layout1.origin.x + ((layout2.origin.x - layout1.origin.x) * position),
                    layout1.origin.y + ((layout2.origin.y - layout1.origin.y) * position),
                    layout1.size.width + ((layout2.size.width - layout1.size.width) * position),
                    layout1.size.height + ((layout2.size.height - layout1.size.height) * position)
                    );
}

- (UIEdgeInsets) getClipInsets:(CGRect)layout visibleLayout:(CGRect)visibleLayout
{
  return UIEdgeInsetsMake(
                          visibleLayout.origin.y - layout.origin.y,
                          visibleLayout.origin.x - layout.origin.x,
                          (layout.origin.y + layout.size.height) - (visibleLayout.origin.y + visibleLayout.size.height),
                          (layout.origin.x + layout.size.width) - (visibleLayout.origin.x + visibleLayout.size.width)
                          );
}

- (UIEdgeInsets) getInterpolatedClipInsets:(CGRect)interpolatedLayout startClipInsets:(UIEdgeInsets)startClipInsets startVisibleLayout:(CGRect)startVisibleLayout endClipInsets:(UIEdgeInsets)endClipInsets endVisibleLayout:(CGRect)endVisibleLayout
{
  UIEdgeInsets clipInsets = UIEdgeInsetsZero;
  
  // Top
  if (!endClipInsets.top && startClipInsets.top && startVisibleLayout.origin.y <= endVisibleLayout.origin.y) {
    clipInsets.top = MAX(0.0f, startVisibleLayout.origin.y - interpolatedLayout.origin.y);
  } else if (!startClipInsets.top && endClipInsets.top && endVisibleLayout.origin.y <= startVisibleLayout.origin.y) {
    clipInsets.top = MAX(0.0f, endVisibleLayout.origin.y - interpolatedLayout.origin.y);
  } else {
    clipInsets.top = startClipInsets.top + ((endClipInsets.top - startClipInsets.top) * _nodePosition);
  }
  
  // Bottom
  if (!endClipInsets.bottom && startClipInsets.bottom && (startVisibleLayout.origin.y + startVisibleLayout.size.height) >= (endVisibleLayout.origin.y + endVisibleLayout.size.height)) {
    clipInsets.bottom = MAX(0.0f, (interpolatedLayout.origin.y + interpolatedLayout.size.height) - (startVisibleLayout.origin.y + startVisibleLayout.size.height));
  } else if (!startClipInsets.bottom && endClipInsets.bottom && (endVisibleLayout.origin.y + endVisibleLayout.size.height) >= (startVisibleLayout.origin.y + startVisibleLayout.size.height)) {
    clipInsets.bottom = MAX(0.0f, (interpolatedLayout.origin.y + interpolatedLayout.size.height) - (endVisibleLayout.origin.y + endVisibleLayout.size.height));
  } else {
    clipInsets.bottom = startClipInsets.bottom + ((endClipInsets.bottom - startClipInsets.bottom) * _nodePosition);
  }
  
  // Left
  if (!endClipInsets.left && startClipInsets.left && startVisibleLayout.origin.x <= endVisibleLayout.origin.x) {
    clipInsets.left = MAX(0.0f, startVisibleLayout.origin.x - interpolatedLayout.origin.x);
  } else if (!startClipInsets.left && endClipInsets.left && endVisibleLayout.origin.x <= startVisibleLayout.origin.x) {
    clipInsets.left = MAX(0.0f, endVisibleLayout.origin.x - interpolatedLayout.origin.x);
  } else {
    clipInsets.left = startClipInsets.left + ((endClipInsets.left - startClipInsets.left) * _nodePosition);
  }
  
  // Right
  if (!endClipInsets.right && startClipInsets.right && (startVisibleLayout.origin.x + startVisibleLayout.size.width) >= (endVisibleLayout.origin.x + endVisibleLayout.size.width)) {
    clipInsets.right = MAX(0.0f, (interpolatedLayout.origin.x + interpolatedLayout.size.width) - (startVisibleLayout.origin.x + startVisibleLayout.size.width));
  } else if (!startClipInsets.right && endClipInsets.right && (endVisibleLayout.origin.x + endVisibleLayout.size.width) >= (startVisibleLayout.origin.x + startVisibleLayout.size.width)) {
    clipInsets.right = MAX(0.0f, (interpolatedLayout.origin.x + interpolatedLayout.size.width) - (endVisibleLayout.origin.x + endVisibleLayout.size.width));
  } else {
    clipInsets.right = startClipInsets.right + ((endClipInsets.right - startClipInsets.right) * _nodePosition);
  }
  
  return clipInsets;
}

- (void)applyShadowStyle:(RNSharedElementStyle*)style
                    view:(UIView*)view
                 opacity:(CGFloat)opacity
{
  CALayer *layer = view.layer;

  layer.opacity = 1.0f;
  layer.backgroundColor = UIColor.clearColor.CGColor;
  layer.borderWidth = 0.0f;
  layer.borderColor = UIColor.clearColor.CGColor;
  layer.cornerRadius = 0.0f;
  layer.mask = nil;
  layer.shadowOpacity = style.shadowOpacity * style.opacity * opacity;
  layer.shadowRadius = style.shadowRadius;
  layer.shadowOffset = style.shadowOffset;
  layer.shadowColor = style.shadowColor.CGColor;
  [style.cornerRadii updateShadowPathForLayer:layer bounds:view.bounds];
}

- (void)applyChromeStyle:(RNSharedElementStyle*)style
              background:(UIView*)backgroundView
                  border:(UIView*)borderView
                 opacity:(CGFloat)opacity
    backgroundMaskLayer:(CAShapeLayer*)backgroundMaskLayer
       borderStrokeLayer:(CAShapeLayer*)borderStrokeLayer
{
  CGFloat planeOpacity = style.opacity * opacity;
  CALayer *backgroundLayer = backgroundView.layer;
  backgroundLayer.opacity = planeOpacity;
  backgroundLayer.backgroundColor = style.backgroundColor.CGColor;
  backgroundLayer.borderWidth = 0.0f;
  backgroundLayer.borderColor = UIColor.clearColor.CGColor;
  backgroundLayer.shadowOpacity = 0.0f;
  backgroundLayer.shadowPath = nil;
  [style.cornerRadii updateClipMaskForLayer:backgroundLayer
                                     bounds:backgroundView.bounds
                                 shapeLayer:backgroundMaskLayer];

  CALayer *borderLayer = borderView.layer;
  borderLayer.opacity = planeOpacity;
  borderLayer.backgroundColor = UIColor.clearColor.CGColor;
  borderLayer.borderWidth = 0.0f;
  borderLayer.borderColor = UIColor.clearColor.CGColor;
  borderLayer.shadowOpacity = 0.0f;
  borderLayer.shadowPath = nil;
  borderLayer.mask = nil;
  borderStrokeLayer.frame = borderView.bounds;
  [style.cornerRadii updateBorderStrokeForLayer:borderStrokeLayer
                                           bounds:borderStrokeLayer.bounds
                                            width:style.borderWidth
                                            color:style.borderColor
                                            style:style.borderStyle];
}

- (void) fireMeasureEvent:(RNSharedElementTransitionItem*) item layout:(CGRect)layout visibleLayout:(CGRect)visibleLayout contentLayout:(CGRect)contentLayout
{
  if (!self.onMeasureNode) return;
  RCTCornerRadii cornerRadii = [item.style.cornerRadii radiiForBounds:_outerStyleView.bounds];
  NSDictionary* eventData = @{
    @"node": item.name,
    @"layout": @{
        @"x": @(layout.origin.x),
        @"y": @(layout.origin.y),
        @"width": @(layout.size.width),
        @"height": @(layout.size.height),
        @"visibleX": @(visibleLayout.origin.x),
        @"visibleY": @(visibleLayout.origin.y),
        @"visibleWidth": @(visibleLayout.size.width),
        @"visibleHeight": @(visibleLayout.size.height),
        @"contentX": @(contentLayout.origin.x),
        @"contentY": @(contentLayout.origin.y),
        @"contentWidth": @(contentLayout.size.width),
        @"contentHeight": @(contentLayout.size.height),
    },
    @"contentType": item.content ? item.content.typeName : @"none",
    // FROZEN CONTRACT: MeasureEvent.style is singular `borderRadius` (Double).
    // We surface the representative (top-left) corner radius; the internal
    // per-corner radii are used only inside native interpolation.
    @"style": @{
        @"borderRadius": @(cornerRadii.topLeftHorizontal)
    }
  };
  self.onMeasureNode(eventData);
}

- (void)invalidateEndpointGeometry
{
  _endpointGeometryValid = NO;
}

- (BOOL)isEndpointGeometryCurrentForBounds:(CGRect)parentBounds
                                startStyle:(RNSharedElementStyle*)startStyle
                                  endStyle:(RNSharedElementStyle*)endStyle
                              startContent:(RNSharedElementContent*)startContent
                                endContent:(RNSharedElementContent*)endContent
                        startAncestorStyle:(RNSharedElementStyle*)startAncestorStyle
                          endAncestorStyle:(RNSharedElementStyle*)endAncestorStyle
{
  return CGRectEqualToRect(_endpointGeometry.superviewBounds, parentBounds) &&
    _endpointGeometry.startStyle == (__bridge void*)startStyle &&
    _endpointGeometry.endStyle == (__bridge void*)endStyle &&
    _endpointGeometry.startContent == (__bridge void*)startContent &&
    _endpointGeometry.endContent == (__bridge void*)endContent &&
    _endpointGeometry.startAncestorStyle == (__bridge void*)startAncestorStyle &&
    _endpointGeometry.endAncestorStyle == (__bridge void*)endAncestorStyle &&
    _endpointGeometry.visibleAncestorIndex == _initialVisibleAncestorIndex;
}

// Resolves every flight-constant endpoint value into overlay coordinates.
// Runs only when an input changed (capture refresh, endpoint identity change,
// session/config change, ancestor pick, or host/superview bounds change) —
// never on a plain progress tick.
- (void)recomputeEndpointGeometryForBounds:(CGRect)parentBounds
{
  RNSharedElementTransitionItem* startItem = [_items objectAtIndex:ITEM_START];
  RNSharedElementTransitionItem* startAncestor = [_items objectAtIndex:ITEM_START_ANCESTOR];
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  RNSharedElementTransitionItem* endAncestor = [_items objectAtIndex:ITEM_END_ANCESTOR];
  RNSharedElementStyle* startStyle = startItem.style;
  RNSharedElementStyle* endStyle = endItem.style;
  RNSharedElementContent* startContent = startItem.content;
  RNSharedElementContent* endContent = endItem.content;

  // Get start layout
  BOOL startCompensate = _initialVisibleAncestorIndex == 1;
  CGRect startLayout = startStyle ? [self normalizeLayout:startStyle.layout compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  CGRect startVisibleLayout = startStyle ? [self normalizeLayout:[startItem visibleLayoutForAncestor:startAncestor] compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  CGRect startContentAtStartLayout = (startStyle && startContent) ? [self normalizeLayout:[startItem contentLayoutForContent:startContent] compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  CGRect endContentAtStartLayout = (startStyle && endContent) ? [self normalizeLayout:[startItem contentLayoutForContent:endContent] compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  UIEdgeInsets startClipInsets = [self getClipInsets:startLayout visibleLayout:startVisibleLayout];

  // Get end layout
  BOOL endCompensate = _initialVisibleAncestorIndex == 0;
  CGRect endLayout = endStyle ? [self normalizeLayout:endStyle.layout compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  CGRect endVisibleLayout = endStyle ? [self normalizeLayout:[endItem visibleLayoutForAncestor:endAncestor] compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  CGRect startContentAtEndLayout = (endStyle && startContent) ? [self normalizeLayout:[endItem contentLayoutForContent:startContent] compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  CGRect endContentAtEndLayout = (endStyle && endContent) ? [self normalizeLayout:[endItem contentLayoutForContent:endContent] compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  UIEdgeInsets endClipInsets = [self getClipInsets:endLayout visibleLayout:endVisibleLayout];

  CGRect effectiveStartLayout = startStyle ? startLayout : endLayout;
  CGRect effectiveEndLayout = endStyle ? endLayout : startLayout;

  _endpointGeometry.startLayout = startLayout;
  _endpointGeometry.startVisibleLayout = startVisibleLayout;
  _endpointGeometry.startContentLayout = startContentAtStartLayout;
  _endpointGeometry.startClipInsets = startClipInsets;
  _endpointGeometry.endLayout = endLayout;
  _endpointGeometry.endVisibleLayout = endVisibleLayout;
  _endpointGeometry.endContentLayout = endContentAtEndLayout;
  _endpointGeometry.endClipInsets = endClipInsets;
  _endpointGeometry.effectiveStartLayout = effectiveStartLayout;
  _endpointGeometry.effectiveEndLayout = effectiveEndLayout;
  _endpointGeometry.startContentEndpoints = RNSharedElementContentEndpoints(
    startContentAtStartLayout,
    startStyle != nil && startContent != nil,
    startContentAtEndLayout,
    endStyle != nil && startContent != nil,
    effectiveStartLayout.size,
    effectiveEndLayout.size
  );
  _endpointGeometry.endContentEndpoints = RNSharedElementContentEndpoints(
    endContentAtStartLayout,
    startStyle != nil && endContent != nil,
    endContentAtEndLayout,
    endStyle != nil && endContent != nil,
    effectiveStartLayout.size,
    effectiveEndLayout.size
  );
  if (startStyle != nil) {
    _endpointGeometry.startCornerRadii =
      [RNSharedElementStyle unboundedCornerRadiiForStyle:startStyle];
  }
  if (endStyle != nil) {
    _endpointGeometry.endCornerRadii =
      [RNSharedElementStyle unboundedCornerRadiiForStyle:endStyle];
  }

  _endpointGeometry.superviewBounds = parentBounds;
  _endpointGeometry.startStyle = (__bridge void*)startStyle;
  _endpointGeometry.endStyle = (__bridge void*)endStyle;
  _endpointGeometry.startContent = (__bridge void*)startContent;
  _endpointGeometry.endContent = (__bridge void*)endContent;
  _endpointGeometry.startAncestorStyle = (__bridge void*)startAncestor.style;
  _endpointGeometry.endAncestorStyle = (__bridge void*)endAncestor.style;
  _endpointGeometry.visibleAncestorIndex = _initialVisibleAncestorIndex;
  _endpointGeometryValid = YES;
}

- (void) updateStyle
{
  if (!_initialLayoutPassCompleted || !_active) return;

  // Local data
  RNSharedElementTransitionItem* startItem = [_items objectAtIndex:ITEM_START];
  RNSharedElementTransitionItem* startAncestor = [_items objectAtIndex:ITEM_START_ANCESTOR];
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  RNSharedElementTransitionItem* endAncestor = [_items objectAtIndex:ITEM_END_ANCESTOR];
  RNSharedElementStyle* startStyle = startItem.style;
  RNSharedElementStyle* endStyle = endItem.style;
  RNSharedElementContent* startContent = startItem.content;
  RNSharedElementContent* endContent = endItem.content;

  // Determine starting scene that is currently visible to the user
  if (_initialVisibleAncestorIndex < 0) {
    RNSharedElementStyle* startAncenstorStyle = startAncestor.style;
    RNSharedElementStyle* endAncestorStyle = endAncestor.style;
    if (startAncenstorStyle && !endAncestorStyle) {
      _initialVisibleAncestorIndex = 0;
    } else if (!startAncenstorStyle && endAncestorStyle) {
      _initialVisibleAncestorIndex = 1;
    } else if (startAncenstorStyle && endAncestorStyle){
      CGFloat startAncestorVisibility = [self getAncestorVisibility:startAncenstorStyle];
      CGFloat endAncestorVisibility = [self getAncestorVisibility:endAncestorStyle];
      _initialVisibleAncestorIndex = endAncestorVisibility > startAncestorVisibility ? 1 : 0;
    }
  }

  if (!startStyle && !endStyle) return;

  // Flight-constant endpoint geometry. Explicit invalidation from every input
  // mutation path is the primary trigger; the pointer/bounds key check below
  // is the per-tick safety net (a stale cache would fly mispositioned).
  CGRect parentBounds = self.superview.bounds;
  if (!_endpointGeometryValid ||
      ![self isEndpointGeometryCurrentForBounds:parentBounds
                                     startStyle:startStyle
                                       endStyle:endStyle
                                   startContent:startContent
                                     endContent:endContent
                           startAncestorStyle:startAncestor.style
                             endAncestorStyle:endAncestor.style]) {
    [self recomputeEndpointGeometryForBounds:parentBounds];
  }
  const RNSharedElementEndpointGeometry* endpointGeometry = &_endpointGeometry;
  CGRect startLayout = endpointGeometry->startLayout;
  CGRect startVisibleLayout = endpointGeometry->startVisibleLayout;
  CGRect startContentLayout = endpointGeometry->startContentLayout;
  UIEdgeInsets startClipInsets = endpointGeometry->startClipInsets;
  CGRect endLayout = endpointGeometry->endLayout;
  CGRect endVisibleLayout = endpointGeometry->endVisibleLayout;
  CGRect endContentLayout = endpointGeometry->endContentLayout;
  UIEdgeInsets endClipInsets = endpointGeometry->endClipInsets;

  RNSharedElementGeometryFrame geometryFrame = RNSharedElementGeometryEvaluate(
    endpointGeometry->effectiveStartLayout,
    endpointGeometry->effectiveEndLayout,
    endpointGeometry->startContentEndpoints,
    endpointGeometry->endContentEndpoints,
    _nodePosition,
    (RNSharedElementGeometryResize)_resize,
    (RNSharedElementGeometryAlign)_align
  );

  // Get interpolated style. Container and both content-plane frames are owned
  // by the pure evaluator above for every animation type.
  RNSharedElementStyle* interpolatedStyle;
  CGRect interpolatedLayout = geometryFrame.container;
  UIEdgeInsets interpolatedClipInsets;
  if (startStyle && endStyle) {
    interpolatedStyle = [RNSharedElementStyle getInterpolatedStyleInto:_interpolatedStyle
                                                                 style1:startStyle
                                                                 style2:endStyle
                                                               position:_nodePosition
                                                                 radii1:endpointGeometry->startCornerRadii
                                                                 radii2:endpointGeometry->endCornerRadii];
    interpolatedClipInsets = [self getInterpolatedClipInsets:interpolatedLayout startClipInsets:startClipInsets startVisibleLayout:startVisibleLayout endClipInsets:endClipInsets endVisibleLayout:endVisibleLayout];
  } else if (startStyle) {
    interpolatedStyle = startStyle;
    interpolatedClipInsets = startClipInsets;
  } else {
    interpolatedStyle = endStyle;
    interpolatedClipInsets = endClipInsets;
  }
  
  // Update frame
  // NOTE: On old arch this used [super reactSetFrame:] (UIView+React). Setting
  // the frame directly is arch-neutral and byte-for-byte equivalent here: the
  // view always occupies the full bounds of its overlay superview. Guarded:
  // this runs on every progress tick, and an unconditional write dirties the
  // layer each frame.
  if (!CGRectEqualToRect(self.frame, parentBounds)) {
    self.frame = parentBounds;
  }
  
  // Update clipping mask (handles scrollview/parent clipping)
  // This kind of clipping is performed at the top level.
  CGFloat clipLeft = interpolatedClipInsets.left != 0.0f ? interpolatedClipInsets.left + interpolatedLayout.origin.x : 0.0f;
  CGFloat clipTop = interpolatedClipInsets.top != 0.0f ? interpolatedClipInsets.top + interpolatedLayout.origin.y : 0.0f;
  CGFloat clipBottom = interpolatedClipInsets.bottom != 0.0f ? parentBounds.size.height - (interpolatedLayout.origin.y + interpolatedLayout.size.height) + interpolatedClipInsets.bottom : 0.0f;
  CGFloat clipRight = interpolatedClipInsets.right != 0.0f ? parentBounds.size.width - (interpolatedLayout.origin.x + interpolatedLayout.size.width) + interpolatedClipInsets.right : 0.0f;

  // Only pay for a mask when clipping is actually needed. In the common
  // card->hero flight (element fully visible, no scrollview clipping) all four
  // clip components are 0, so the mask would cover everything and clip nothing
  // while still forcing a full-screen offscreen compositing pass every frame.
  // Skip it entirely in that case; otherwise reuse the single ivar mask and
  // update only its frame. Its actions dictionary suppresses implicit bounds
  // and position animations without allocating a transaction on every tick.
  if (clipLeft != 0.0f || clipTop != 0.0f || clipBottom != 0.0f || clipRight != 0.0f) {
    CGRect clipFrame = CGRectMake(
                                  clipLeft,
                                  clipTop,
                                  parentBounds.size.width - clipLeft - clipRight,
                                  parentBounds.size.height - clipTop - clipBottom);
    if (!CGRectEqualToRect(_clipMaskLayer.frame, clipFrame)) _clipMaskLayer.frame = clipFrame;
    if (self.layer.mask != _clipMaskLayer) self.layer.mask = _clipMaskLayer;
  } else if (self.layer.mask != nil) {
    self.layer.mask = nil;
  }
  
  // Render the surface as independent planes. Shadow is always drawn once.
  // Background/border chrome is also drawn once, but its weight depends on
  // whether an endpoint snapshot already contains that endpoint's chrome.
  // Captured pixels sit between the fill and foreground-border planes. Keeping
  // these planes separate prevents double-composited chrome during a fade.
  _outerStyleView.frame = interpolatedLayout;
  [self applyShadowStyle:interpolatedStyle
                    view:_outerStyleView
                 opacity:RNSharedElementShadowPlaneOpacity(
                   _animation,
                   _nodePosition
                 )];

  BOOL moveUsesEndContent = RNSharedElementMoveUsesEndContent(
    _animation,
    _moveContent,
    _startNodeConfigured,
    _endNodeConfigured
  );
  RNSharedElementContent* primaryContent = moveUsesEndContent
    ? endContent
    : startContent;
  BOOL startIncludesChrome = startContent.includesChrome;
  BOOL endIncludesChrome = endContent.includesChrome;
  CGFloat chromeOpacity = 1.0f;
  switch (_animation) {
    case RNSharedElementAnimationMove:
      chromeOpacity = primaryContent.includesChrome ? 0.0f : 1.0f;
      break;
    case RNSharedElementAnimationFadeIn:
      chromeOpacity = endIncludesChrome ? 0.0f : _nodePosition;
      break;
    case RNSharedElementAnimationFadeOut:
      chromeOpacity = startIncludesChrome ? 0.0f : (1.0f - _nodePosition);
      break;
    case RNSharedElementAnimationFade:
      if (startIncludesChrome && endIncludesChrome) {
        chromeOpacity = 0.0f;
      } else if (startIncludesChrome) {
        chromeOpacity = _nodePosition;
      } else if (endIncludesChrome) {
        chromeOpacity = 1.0f - _nodePosition;
      }
      break;
  }

  CGRect planeFrame = _outerStyleView.bounds;
  _chromeStyleView.frame = planeFrame;
  _borderStyleView.frame = planeFrame;
  [self applyChromeStyle:interpolatedStyle
              background:_chromeStyleView
                  border:_borderStyleView
                 opacity:chromeOpacity
     backgroundMaskLayer:_outerCornerMaskLayer
        borderStrokeLayer:_borderStrokeLayer];
  
  // Update inner clip view. This view holds the image/content views
  // inside and clips their content.
  _innerClipView.frame = planeFrame;
  _innerClipView.layer.opacity = interpolatedStyle.opacity;
  [interpolatedStyle.cornerRadii updateClipMaskForLayer:_innerClipView.layer
                                                 bounds:_innerClipView.bounds
                                             shapeLayer:_innerCornerMaskLayer];
  _innerClipView.layer.masksToBounds = geometryFrame.clipsContent;
  
  // Geometry is shared by all animation modes. MOVE chooses one immutable
  // semantic pixel plane; fades render both planes using the same evaluated
  // resize/alignment policy.
  UIView* contentView1 = (primaryContent.type == RNSharedElementContentTypeSnapshotView)
    ? primaryContent.data
    : _primaryImageView;
  if (contentView1.superview != _innerClipView) [_innerClipView addSubview:contentView1];
  if (_animation == RNSharedElementAnimationMove) {
    contentView1.frame = moveUsesEndContent
      ? geometryFrame.endContent
      : geometryFrame.startContent;
    contentView1.layer.opacity = 1.0f;
  } else {
    UIView* contentView2 = (endContent.type == RNSharedElementContentTypeSnapshotView)
      ? endContent.data
      : _secondaryImageView;
    if (contentView2.superview != _innerClipView) [_innerClipView addSubview:contentView2];
    contentView1.frame = geometryFrame.startContent;
    contentView2.frame = geometryFrame.endContent;
    
    // Fade
    if (_animation == RNSharedElementAnimationFadeIn) {
      // Fade-in
      contentView1.layer.opacity = 0.0f;
      contentView2.layer.opacity = _nodePosition;
    }
    else if (_animation == RNSharedElementAnimationFadeOut) {
      // Fade-out
      contentView1.layer.opacity = 1.0f - _nodePosition;
      contentView2.layer.opacity = 0.0f;
    }
    else {
      // Cross-fade. A naive complementary fade (both layers semi-transparent)
      // dips composited coverage to ~0.75 at the midpoint, letting the
      // background bleed through. When both content views converge to the same
      // interpolated region (auto/stretch), do a true cross-dissolve instead:
      // keep the lower layer fully opaque and fade only the top over it, so
      // coverage stays ~1 throughout. For resize none/clip the two content
      // sizes can differ, so fall back to the complementary fade to avoid the
      // larger lower layer poking past the top.
      CGFloat crossFade = _nodePosition;
      // The lower plane may remain opaque only when both rasters cover the
      // same region. Different-aspect AUTO content must use complementary
      // alpha or the source can poke through at the destination.
      BOOL canKeepBottomOpaque = RNSharedElementGeometryCanKeepBottomOpaque(
        (RNSharedElementGeometryResize)_resize,
        startContent.isOpaque,
        endContent.isOpaque,
        geometryFrame.startContent,
        geometryFrame.endContent
      );
      contentView1.layer.opacity = canKeepBottomOpaque
        ? 1.0f
        : (1.0f - crossFade);
      contentView2.layer.opacity = crossFade;
    }
  }
  
  // Fire events
  if ((startAncestor.style != nil) && !startAncestor.hasCalledOnMeasure) {
    startAncestor.hasCalledOnMeasure = YES;
    startItem.hasCalledOnMeasure = NO;
    CGRect ancestorLayout = [self.superview convertRect:startAncestor.style.layout fromView:nil];
    [self fireMeasureEvent:startAncestor layout:ancestorLayout visibleLayout:ancestorLayout contentLayout:ancestorLayout];
  }
  if ((startItem.style != nil) && (startItem.content != nil) && !startItem.hasCalledOnMeasure) {
    startItem.hasCalledOnMeasure = YES;
    [self fireMeasureEvent:startItem layout:startLayout visibleLayout:startVisibleLayout contentLayout:startContentLayout];
  }
  if ((endAncestor.style != nil) && !endAncestor.hasCalledOnMeasure) {
    endAncestor.hasCalledOnMeasure = YES;
    endItem.hasCalledOnMeasure = NO;
    CGRect ancestorLayout = [self.superview convertRect:endAncestor.style.layout fromView:nil];
    [self fireMeasureEvent:endAncestor layout:ancestorLayout visibleLayout:ancestorLayout contentLayout:ancestorLayout];
  }
  if ((endItem.style != nil) && (endItem.content != nil) && !endItem.hasCalledOnMeasure) {
    endItem.hasCalledOnMeasure = YES;
    [self fireMeasureEvent:endItem layout:endLayout visibleLayout:endVisibleLayout contentLayout:endContentLayout];
  }
}

- (void)didMoveToSuperview
{
  [super didMoveToSuperview];
  // Cached rects are expressed in superview coordinates; a re-parent changes
  // the coordinate basis even when the new superview has identical bounds.
  [self invalidateEndpointGeometry];
}

- (void) hostBoundsDidChange:(CGRect)bounds
{
  // The host (= superview) bounds are a cache input. The per-tick bounds
  // equality check would also catch this, but a bounds-preserving relayout can
  // still move the host within the window, so invalidate explicitly.
  [self invalidateEndpointGeometry];
  // Only after the frame bounds have been set by the RN layout-system
  // we schedule a layout-fetch to run after these updates to ensure
  // that Yoga/UIManager has finished the initial layout pass.
  if (_reactFrameSet == NO) {
    //NSLog(@"hostBoundsDidChange: %@", NSStringFromCGRect(bounds));
    _reactFrameSet = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
      self->_initialLayoutPassCompleted = YES;
      [self requestStylesAndContent];
      [self updateStyle];
      [self updateNodeVisibility];
      [self updateLifecycle];
    });
  }

  // When react attempts to change the frame on this view,
  // override that and apply our own measured frame and styles
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

@end
