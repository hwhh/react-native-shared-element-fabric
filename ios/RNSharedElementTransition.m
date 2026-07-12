//
//  RNSharedElementTransition.m
//  react-native-shared-element
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreImage/CoreImage.h>
#import <React/RCTDefines.h>
#import <React/UIView+React.h>
#import "RNSharedElementTransition.h"
#import "RNSharedElementTransitionItem.h"
#import "RNSharedElementTransitionMath.h"

#define ITEM_START_ANCESTOR 0
#define ITEM_END_ANCESTOR 1
#define ITEM_START 2
#define ITEM_END 3
#define RNSE_CAPTURE_TIMEOUT_SECONDS 1.25

#ifdef DEBUG
#define DebugLog(...) NSLog(__VA_ARGS__)
#else
#define DebugLog(...) (void)0
#endif

@interface RNSharedElementTransition ()
- (void)setNode:(RNSharedElementNode*)node forItemAtIndex:(NSUInteger)index;
- (void)reloadContentRenderers;
- (void)cancelCaptureDeadline;
- (void)ensureCaptureDeadline;
- (void)cancelPendingRequests;
@end

@implementation RNSharedElementTransition
{
  NSArray* _items;
  UIView* _outerStyleView;
  UIView* _innerClipView;
  UIImageView* _primaryImageView;
  UIImageView* _secondaryImageView;
  RNSharedElementStyle* _interpolatedStyle;
  CALayer* _clipMaskLayer;
  CAShapeLayer* _outerCornerMaskLayer;
  CAShapeLayer* _innerCornerMaskLayer;
  BOOL _reactFrameSet;
  BOOL _initialLayoutPassCompleted;
  int _initialVisibleAncestorIndex;
  BOOL _startReadyEmitted;
  BOOL _endReadyEmitted;
  BOOL _readyEmitted;
  BOOL _restoredEmitted;
  BOOL _captureDeadlineScheduled;
  BOOL _captureFailureEmitted;
  NSUInteger _captureDeadlineGeneration;
  NSInteger _failedTransitionId;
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
    _animation = RNSharedElementAnimationMove;
    _resize = RNSharedElementResizeAuto;
    _align = RNSharedElementAlignAuto;
    _reactFrameSet = NO;
    _initialLayoutPassCompleted = NO;
    _initialVisibleAncestorIndex = -1;
    _captureDeadlineScheduled = NO;
    _captureFailureEmitted = NO;
    _captureDeadlineGeneration = 0;
    _failedTransitionId = NSNotFound;
    self.userInteractionEnabled = NO;
    
    _outerStyleView = [[UIImageView alloc]init];
    _outerStyleView.userInteractionEnabled = NO;
    _outerStyleView.frame = self.bounds;
    [self addSubview:_outerStyleView];
    
    _innerClipView = [[UIImageView alloc]init];
    _innerClipView.userInteractionEnabled = NO;
    _innerClipView.frame = self.bounds;
    _innerClipView.layer.masksToBounds = YES;
    [_outerStyleView addSubview:_innerClipView];
    
    _primaryImageView = [self createImageView];
    _secondaryImageView = [self createImageView];
    _interpolatedStyle = [[RNSharedElementStyle alloc] init];

    // Single reusable clip mask, created once. Assigned to self.layer.mask only
    // when parent/scrollview clipping is actually needed; only its .frame is
    // mutated per-frame (see -updateStyle). Avoids a per-frame CALayer alloc and,
    // more importantly, the offscreen compositing pass a non-nil mask forces.
    NSDictionary<NSString*, id>* disabledLayerActions = @{
      @"bounds": [NSNull null],
      @"path": [NSNull null],
      @"position": [NSNull null]
    };
    _clipMaskLayer = [[CALayer alloc] init];
    _clipMaskLayer.backgroundColor = [UIColor whiteColor].CGColor;
    _clipMaskLayer.actions = disabledLayerActions;

    // Asymmetric corner masks are renderer resources, not style values. Keep
    // one shape layer per target layer and mutate only its path during
    // progress updates. Disabling the path action prevents Core Animation from
    // creating an implicit animation object for each frame.
    _outerCornerMaskLayer = [[CAShapeLayer alloc] init];
    _outerCornerMaskLayer.actions = disabledLayerActions;
    _innerCornerMaskLayer = [[CAShapeLayer alloc] init];
    _innerCornerMaskLayer.actions = disabledLayerActions;
  }
  
  return self;
}

- (void)removeFromSuperview
{
  [self cancelCaptureDeadline];
  [self cancelPendingRequests];
  [super removeFromSuperview];
}

- (void)dealloc
{
  for (RNSharedElementTransitionItem* item in _items) {
    item.node = nil;
  }
}

- (UIImageView*) createImageView
{
  UIImageView* imageView = [[UIImageView alloc]init];
  imageView.contentMode = UIViewContentModeScaleToFill;
  imageView.userInteractionEnabled = NO;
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
  if (previousNode != node) [previousNode cancelRequests:self];

  // The item setter balances the redundant acquire when the pointer is equal,
  // so always forward the assignment before deciding whether state changed.
  item.node = node;
  if (previousNode == node) return;

  _initialVisibleAncestorIndex = -1;
  [self resetReadiness];
  [self reloadContentRenderers];
  [self updateStyle];
  [self updateNodeVisibility];
  [self ensureCaptureDeadline];
}

- (void)setNodePosition:(CGFloat)nodePosition
{
  CGFloat sanitizedPosition = (CGFloat)RNSharedElementSanitizeNodePosition((double)nodePosition);
  if (_nodePosition != sanitizedPosition) {
    _nodePosition = sanitizedPosition;
    [self updateStyle];
  }
}

- (void)setTransitionId:(NSInteger)transitionId
{
  if (_transitionId == transitionId) return;
  [self cancelCaptureDeadline];
  [self cancelPendingRequests];
  if (_active) [self restoreEndpoints];
  _transitionId = transitionId;
  _failedTransitionId = NSNotFound;
  _captureFailureEmitted = NO;
  _restoredEmitted = NO;
  [self resetReadiness];
  for (RNSharedElementTransitionItem* item in _items) [item restartSession];
  if (_active) {
    _outerStyleView.hidden = NO;
    [self hostDidFinalizeProps];
    [self updateStyle];
    [self updateNodeVisibility];
    [self updateLifecycle];
    [self ensureCaptureDeadline];
  }
}

- (void)setActive:(BOOL)active
{
  // A failed capture is terminal for its immutable session. React may still
  // commit the old `active=true` prop before it processes the failure event;
  // do not let that stale commit restart the retry loop and hide content again.
  if (active && _failedTransitionId == _transitionId) return;
  if (_active == active) return;
  _active = active;
  if (!active) {
    [self cancelCaptureDeadline];
    [self cancelPendingRequests];
    [self restoreEndpoints];
    return;
  }

  _captureFailureEmitted = NO;
  _restoredEmitted = NO;
  [self resetReadiness];
  for (RNSharedElementTransitionItem* item in _items) [item restartSession];
  _outerStyleView.hidden = NO;
  [self hostDidFinalizeProps];
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
  [self ensureCaptureDeadline];
}

- (void) setAnimation:(RNSharedElementAnimation)animation
{
  if (_animation != animation) {
    _animation = animation;
    [self reloadContentRenderers];
    [self updateStyle];
    [self updateNodeVisibility];
  }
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
  BOOL startReady = [self isItemReady:startItem];
  BOOL endReady = [self isItemReady:endItem];
  BOOL hasEndpoint = startItem.node != nil || endItem.node != nil;
  BOOL allPresentEndpointsReady = hasEndpoint &&
    (startItem.node == nil || startReady) &&
    (endItem.node == nil || endReady);
  for (RNSharedElementTransitionItem* item in _items) {
    BOOL hidden = _active && allPresentEndpointsReady && [self isItemReady:item];
    if (hidden && (_animation == RNSharedElementAnimationFadeIn) && [item.name isEqualToString:@"startNode"]) hidden = NO;
    if (hidden && (_animation == RNSharedElementAnimationFadeOut) && [item.name isEqualToString:@"endNode"]) hidden = NO;
    item.hidden = hidden;
  }
}

- (BOOL)isItemReady:(RNSharedElementTransitionItem*)item
{
  return item.node != nil && item.style != nil && item.content != nil;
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
    [self cancelCaptureDeadline];
    return;
  }
  RNSharedElementTransitionItem* startItem = [_items objectAtIndex:ITEM_START];
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  BOOL startReady = [self isItemReady:startItem];
  BOOL endReady = [self isItemReady:endItem];

  if (startReady && !_startReadyEmitted) {
    _startReadyEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"start-ready", @"");
  }
  if (endReady && !_endReadyEmitted) {
    _endReadyEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"end-ready", @"");
  }
  if (startReady && endReady && !_readyEmitted) {
    _readyEmitted = YES;
    if (_onLifecycle) _onLifecycle(@"ready", @"");
  }
  [self ensureCaptureDeadline];
}

- (void)cancelPendingRequests
{
  for (RNSharedElementTransitionItem* item in _items) {
    [item.node cancelRequests:self];
  }
}

- (void)cancelCaptureDeadline
{
  _captureDeadlineScheduled = NO;
  _captureDeadlineGeneration++;
}

- (void)ensureCaptureDeadline
{
  if (!_active || !_initialLayoutPassCompleted || _captureFailureEmitted) {
    [self cancelCaptureDeadline];
    return;
  }

  RNSharedElementTransitionItem* startItem = [_items objectAtIndex:ITEM_START];
  RNSharedElementTransitionItem* endItem = [_items objectAtIndex:ITEM_END];
  BOOL startPending = startItem.node != nil && ![self isItemReady:startItem];
  BOOL endPending = endItem.node != nil && ![self isItemReady:endItem];
  if (!startPending && !endPending) {
    [self cancelCaptureDeadline];
    return;
  }
  if (_captureDeadlineScheduled) return;

  _captureDeadlineScheduled = YES;
  NSUInteger generation = ++_captureDeadlineGeneration;
  __weak RNSharedElementTransition* weakSelf = self;
  dispatch_after(
    dispatch_time(DISPATCH_TIME_NOW,
                  (int64_t)(RNSE_CAPTURE_TIMEOUT_SECONDS * NSEC_PER_SEC)),
    dispatch_get_main_queue(),
    ^{
      RNSharedElementTransition* strongSelf = weakSelf;
      if (strongSelf == nil ||
          !strongSelf->_captureDeadlineScheduled ||
          generation != strongSelf->_captureDeadlineGeneration ||
          !strongSelf->_active) return;

      strongSelf->_captureDeadlineScheduled = NO;
      RNSharedElementTransitionItem* currentStart =
        [strongSelf->_items objectAtIndex:ITEM_START];
      RNSharedElementTransitionItem* currentEnd =
        [strongSelf->_items objectAtIndex:ITEM_END];
      BOOL currentStartPending = currentStart.node != nil &&
        ![strongSelf isItemReady:currentStart];
      BOOL currentEndPending = currentEnd.node != nil &&
        ![strongSelf isItemReady:currentEnd];
      if (!currentStartPending && !currentEndPending) return;

      NSString* reason = currentStartPending && currentEndPending
        ? @"start-and-end-capture-timeout"
        : (currentStartPending
            ? @"start-capture-timeout"
            : @"end-capture-timeout");
      strongSelf->_captureFailureEmitted = YES;
      strongSelf->_failedTransitionId = strongSelf->_transitionId;
      if (strongSelf->_onLifecycle) {
        strongSelf->_onLifecycle(@"capture-failed", reason);
      }
      strongSelf.active = NO;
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
  if (!_active) return;
  for (RNSharedElementTransitionItem* item in _items) {
    if (_initialLayoutPassCompleted && item.needsLayout) {
      item.needsLayout = NO;
      [item.node requestStyle:self];
    }
    // Nodes can be assigned AFTER the one-time initial-layout content fetch in
    // -hostBoundsDidChange: (under Fabric the source view often mounts a frame
    // later than the transition, so the node resolves on a subsequent
    // updateProps). Without this, late nodes get their style but never their
    // content, and the flying clone renders blank. Mirror the initial-pass block.
    if (_initialLayoutPassCompleted && item.needsContent) {
      item.needsContent = NO;
      [item.node requestContent:self];
    }
  }
  [self updateNodeVisibility];
  [self updateLifecycle];
  [self ensureCaptureDeadline];
}

#ifndef RCT_NEW_ARCH_ENABLED
- (void) didSetProps:(NSArray<NSString *> *)changedProps
{
  [self hostDidFinalizeProps];
}
#endif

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

  if ((startContent.type == RNSharedElementContentTypeSnapshotImage) ||
      (startContent.type == RNSharedElementContentTypeRawImage)) {
    [self updateViewWithImage:_primaryImageView image:(UIImage*)startContent.data];
  }

  // MOVE has semantic identity: it renders START content for the full flight.
  // Other modes render both endpoints and therefore need the secondary image.
  if (_animation != RNSharedElementAnimationMove &&
      ((endContent.type == RNSharedElementContentTypeSnapshotImage) ||
       (endContent.type == RNSharedElementContentTypeRawImage))) {
    [self updateViewWithImage:_secondaryImageView image:(UIImage*)endContent.data];
  }
}

- (void) didLoadContent:(RNSharedElementContent*)content node:(id)node
{
  // NSLog(@"didLoadContent: %@", content);
  BOOL matched = NO;
  for (RNSharedElementTransitionItem* item in _items) {
    if (!item.isAncestor && item.node == node) {
      item.content = content;
      matched = YES;
    }
  }
  if (!matched) return;

  [self reloadContentRenderers];
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

- (void) didLoadStyle:(RNSharedElementStyle *)style node:(RNSharedElementNode*)node
{
  // NSLog(@"didLoadStyle: %@", NSStringFromCGRect(style.layout));
  BOOL matched = NO;
  for (RNSharedElementTransitionItem* item in _items) {
    if (item.node == node) {
      item.style = style;
      matched = YES;
    }
  }
  if (!matched) return;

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

- (void)applyStyle:(RNSharedElementStyle*)style
              view:(UIView*)view
   suppressChrome:(BOOL)suppressChrome
   cornerMaskLayer:(CAShapeLayer*)cornerMaskLayer
{
  CALayer *layer = view.layer;
  
  layer.opacity = style.opacity;
  layer.backgroundColor = suppressChrome ? UIColor.clearColor.CGColor : style.backgroundColor.CGColor;
  layer.borderWidth = suppressChrome ? 0.0f : style.borderWidth;
  layer.borderColor = suppressChrome ? UIColor.clearColor.CGColor : style.borderColor.CGColor;
  layer.shadowOpacity = style.shadowOpacity;
  layer.shadowRadius = style.shadowRadius;
  layer.shadowOffset = style.shadowOffset;
  layer.shadowColor = style.shadowColor.CGColor;
  [style.cornerRadii updateShadowPathForLayer:layer bounds:view.bounds];
  [style.cornerRadii updateClipMaskForLayer:layer
                                     bounds:view.bounds
                                 shapeLayer:cornerMaskLayer];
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
  
  // Get start layout
  BOOL startCompensate = _initialVisibleAncestorIndex == 1;
  CGRect startLayout = startStyle ? [self normalizeLayout:startStyle.layout compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  CGRect startVisibleLayout = startStyle ? [self normalizeLayout:[startItem visibleLayoutForAncestor:startAncestor] compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  CGRect startContentLayout = startStyle ? [self normalizeLayout:[startItem contentLayoutForContent:startItem.content] compensateForTransforms:startCompensate ancestor:startAncestor otherAncestor:endAncestor] : CGRectZero;
  UIEdgeInsets startClipInsets = [self getClipInsets:startLayout visibleLayout:startVisibleLayout];
  
  // Get end layout
  BOOL endCompensate = _initialVisibleAncestorIndex == 0;
  CGRect endLayout = endStyle ? [self normalizeLayout:endStyle.layout compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  CGRect endVisibleLayout = endStyle ? [self normalizeLayout:[endItem visibleLayoutForAncestor:endAncestor] compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  CGRect endContentLayout = endStyle ?  [self normalizeLayout:[endItem contentLayoutForContent:(endItem.content ? endItem.content : startItem.content)] compensateForTransforms:endCompensate ancestor:endAncestor otherAncestor:startAncestor] : CGRectZero;
  UIEdgeInsets endClipInsets = [self getClipInsets:endLayout visibleLayout:endVisibleLayout];
  
  // Get interpolated style & layout
  RNSharedElementStyle* interpolatedStyle;
  CGRect interpolatedLayout;
  CGRect interpolatedContentLayout;
  UIEdgeInsets interpolatedClipInsets;
  if (!startStyle && !endStyle) return;
  if (startStyle && endStyle) {
    interpolatedStyle = [RNSharedElementStyle getInterpolatedStyleInto:_interpolatedStyle
                                                                 style1:startStyle
                                                                 style2:endStyle
                                                               position:_nodePosition];
    interpolatedLayout = [self getInterpolatedLayout:startLayout layout2:endLayout position:_nodePosition];
    interpolatedClipInsets = [self getInterpolatedClipInsets:interpolatedLayout startClipInsets:startClipInsets startVisibleLayout:startVisibleLayout endClipInsets:endClipInsets endVisibleLayout:endVisibleLayout];
    interpolatedContentLayout = [self getInterpolatedLayout:startContentLayout layout2:endContentLayout position:_nodePosition];
  } else if (startStyle) {
    interpolatedStyle = startStyle;
    interpolatedLayout = startLayout;
    interpolatedClipInsets = startClipInsets;
    interpolatedContentLayout = startContentLayout;
  } else {
    interpolatedStyle = endStyle;
    interpolatedLayout = endLayout;
    interpolatedClipInsets = endClipInsets;
    interpolatedContentLayout = endContentLayout;
  }
  
  // Update frame
  CGRect parentBounds = self.superview.bounds;
  // NOTE: On old arch this used [super reactSetFrame:] (UIView+React). Setting
  // the frame directly is arch-neutral and byte-for-byte equivalent here: the
  // view always occupies the full bounds of its overlay superview.
  self.frame = parentBounds;
  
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
  
  // Update outer style view. This view has all styles such as border-color,
  // background color, and shadow. Because of the shadow, the view itsself
  // does not mask its bounds, otherwise the shadow isn't visible.
  _outerStyleView.frame = interpolatedLayout;
  BOOL contentIncludesChrome = _animation == RNSharedElementAnimationMove
    ? startItem.content.includesChrome
    : (startItem.content.includesChrome || endItem.content.includesChrome);
  [self applyStyle:interpolatedStyle
              view:_outerStyleView
   suppressChrome:contentIncludesChrome
   cornerMaskLayer:_outerCornerMaskLayer];
  
  // Update inner clip view. This view holds the image/content views
  // inside and clips their content.
  CGRect innerClipFrame = interpolatedLayout;
  innerClipFrame.origin.x = 0;
  innerClipFrame.origin.y = 0;
  _innerClipView.frame = innerClipFrame;
  [interpolatedStyle.cornerRadii updateClipMaskForLayer:_innerClipView.layer
                                                 bounds:_innerClipView.bounds
                                             shapeLayer:_innerCornerMaskLayer];
  _innerClipView.layer.masksToBounds = _resize != RNSharedElementResizeNone;
  
  // Update content
  UIView* contentView1 = (startItem.content && startItem.content.type == RNSharedElementContentTypeSnapshotView) ? startItem.content.data : _primaryImageView;
  if (contentView1.superview != _innerClipView) [_innerClipView addSubview:contentView1];
  if (_animation == RNSharedElementAnimationMove) {

    // In case of move, we correctly calculate the content-frame
    // and interpolate between the start- and end-state, assuming
    // that the start- and end-content (image) has the same aspect-ratio
    CGRect contentFrame = interpolatedContentLayout;
    contentFrame.origin.x -= interpolatedLayout.origin.x;
    contentFrame.origin.y -= interpolatedLayout.origin.y;
    contentView1.frame = contentFrame;
    contentView1.layer.opacity = 1.0f;
  }
  else {
    // Update content-view 2
    UIView* contentView2 = (endItem.content && endItem.content.type == RNSharedElementContentTypeSnapshotView) ? endItem.content.data : _secondaryImageView;
    if (contentView2.superview != _innerClipView) [_innerClipView addSubview:contentView2];
    
    // In all other cases, animate and interpolate both the start- and
    // end views to look like each other
    CGRect startContentLayout2 = startStyle ? [RNSharedElementContent layoutForRect:endStyle ? endContentLayout : startContentLayout content:startItem.content contentMode:startStyle.contentMode reverse:YES] : CGRectZero;
    CGRect endContentLayout1 = endStyle ? [RNSharedElementContent layoutForRect:startStyle ? startContentLayout : endContentLayout content:endItem.content contentMode:endStyle.contentMode reverse:YES] : CGRectZero;
    
    // Calculate interpolated layout
    CGRect startInterpolatedContentLayout = [self getInterpolatedLayout:startContentLayout layout2:startContentLayout2 position:_nodePosition];
    CGRect endInterpolatedContentLayout = [self getInterpolatedLayout:endContentLayout1 layout2:endContentLayout position:_nodePosition];
    
    // Calculate new size
    switch (_resize) {
      case RNSharedElementResizeAuto:
        // Nothing to do
        break;
      case RNSharedElementResizeStretch:
        // Stretch the content to fully fill the interpolated frame (distorting
        // aspect-ratio as needed). Without this, 'stretch' silently behaved
        // identically to 'auto'.
        startInterpolatedContentLayout.size = interpolatedLayout.size;
        endInterpolatedContentLayout.size = interpolatedLayout.size;
        break;
      case RNSharedElementResizeClip:
      case RNSharedElementResizeNone:
        startInterpolatedContentLayout.size = startContentLayout.size;
        endInterpolatedContentLayout.size = endContentLayout.size;
        break;
    }
    
    // Calculate new origin
    switch (_align) {
      case RNSharedElementAlignLeftTop:
        startInterpolatedContentLayout.origin.x = 0;
        startInterpolatedContentLayout.origin.y = 0;
        endInterpolatedContentLayout.origin.x = 0;
        endInterpolatedContentLayout.origin.y = 0;
        break;
      case RNSharedElementAlignLeftCenter:
        startInterpolatedContentLayout.origin.x = 0;
        startInterpolatedContentLayout.origin.y = (interpolatedLayout.size.height - startInterpolatedContentLayout.size.height) / 2;
        endInterpolatedContentLayout.origin.x = 0;
        endInterpolatedContentLayout.origin.y = (interpolatedLayout.size.height - endInterpolatedContentLayout.size.height) / 2;
        break;
      case RNSharedElementAlignLeftBottom:
        startInterpolatedContentLayout.origin.x = 0;
        startInterpolatedContentLayout.origin.y = interpolatedLayout.size.height - startInterpolatedContentLayout.size.height;
        endInterpolatedContentLayout.origin.x = 0;
        endInterpolatedContentLayout.origin.y = interpolatedLayout.size.height - endInterpolatedContentLayout.size.height;
        break;
      case RNSharedElementAlignRightTop:
        startInterpolatedContentLayout.origin.x = interpolatedLayout.size.width - startInterpolatedContentLayout.size.width;
        startInterpolatedContentLayout.origin.y = 0;
        endInterpolatedContentLayout.origin.x = interpolatedLayout.size.width - endInterpolatedContentLayout.size.width;
        endInterpolatedContentLayout.origin.y = 0;
        break;
      case RNSharedElementAlignRightCenter:
        startInterpolatedContentLayout.origin.x = interpolatedLayout.size.width - startInterpolatedContentLayout.size.width;
        startInterpolatedContentLayout.origin.y = (interpolatedLayout.size.height - startInterpolatedContentLayout.size.height) / 2;
        endInterpolatedContentLayout.origin.x = interpolatedLayout.size.width - endInterpolatedContentLayout.size.width;
        endInterpolatedContentLayout.origin.y = (interpolatedLayout.size.height - endInterpolatedContentLayout.size.height) / 2;
        break;
      case RNSharedElementAlignRightBottom:
        startInterpolatedContentLayout.origin.x = interpolatedLayout.size.width - startInterpolatedContentLayout.size.width;
        startInterpolatedContentLayout.origin.y = interpolatedLayout.size.height - startInterpolatedContentLayout.size.height;
        endInterpolatedContentLayout.origin.x = interpolatedLayout.size.width - endInterpolatedContentLayout.size.width;
        endInterpolatedContentLayout.origin.y = interpolatedLayout.size.height - endInterpolatedContentLayout.size.height;
        break;
      case RNSharedElementAlignCenterTop:
        startInterpolatedContentLayout.origin.x = (interpolatedLayout.size.width - startInterpolatedContentLayout.size.width) / 2;
        startInterpolatedContentLayout.origin.y = 0;
        endInterpolatedContentLayout.origin.x = (interpolatedLayout.size.width - endInterpolatedContentLayout.size.width) / 2;
        endInterpolatedContentLayout.origin.y = 0;
        break;
      case RNSharedElementAlignAuto:
      case RNSharedElementAlignCenterCenter:
        startInterpolatedContentLayout.origin.x = (interpolatedLayout.size.width - startInterpolatedContentLayout.size.width) / 2;
        startInterpolatedContentLayout.origin.y = (interpolatedLayout.size.height - startInterpolatedContentLayout.size.height) / 2;
        endInterpolatedContentLayout.origin.x = (interpolatedLayout.size.width - endInterpolatedContentLayout.size.width) / 2;
        endInterpolatedContentLayout.origin.y = (interpolatedLayout.size.height - endInterpolatedContentLayout.size.height) / 2;
        break;
      case RNSharedElementAlignCenterBottom:
        startInterpolatedContentLayout.origin.x = (interpolatedLayout.size.width - startInterpolatedContentLayout.size.width) / 2;
        startInterpolatedContentLayout.origin.y = interpolatedLayout.size.height - startInterpolatedContentLayout.size.height;
        endInterpolatedContentLayout.origin.x = (interpolatedLayout.size.width - endInterpolatedContentLayout.size.width) / 2;
        endInterpolatedContentLayout.origin.y = interpolatedLayout.size.height - endInterpolatedContentLayout.size.height;
        break;
    }
    
    // Update start node
    contentView1.frame = startInterpolatedContentLayout;
    
    // Update end node
    contentView2.frame = endInterpolatedContentLayout;
    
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
      BOOL convergingSizes = (_resize == RNSharedElementResizeAuto) || (_resize == RNSharedElementResizeStretch);
      // The keep-bottom-opaque dissolve is only correct for fully-opaque raster
      // content (photos). Snapshot bitmaps carry alpha (their container styles
      // are stripped and drawn by the style layer instead), where an opaque
      // bottom layer would double-expose glyphs through the fading top — use
      // the complementary fade for those.
      BOOL opaqueContent = (startItem.content && startItem.content.type == RNSharedElementContentTypeRawImage);
      contentView1.layer.opacity = (convergingSizes && opaqueContent) ? 1.0f : (1.0f - crossFade);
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

- (void) hostBoundsDidChange:(CGRect)bounds
{
  // Only after the frame bounds have been set by the RN layout-system
  // we schedule a layout-fetch to run after these updates to ensure
  // that Yoga/UIManager has finished the initial layout pass.
  if (_reactFrameSet == NO) {
    //NSLog(@"hostBoundsDidChange: %@", NSStringFromCGRect(bounds));
    _reactFrameSet = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
      if (self->_active) {
        for (RNSharedElementTransitionItem* item in self->_items) {
          if (item.needsLayout) {
            item.needsLayout = NO;
            [item.node requestStyle:self];
          }
          if (item.needsContent) {
            item.needsContent = NO;
            [item.node requestContent:self];
          }
        }
      }
      self->_initialLayoutPassCompleted = YES;
      [self updateStyle];
      [self updateNodeVisibility];
      [self updateLifecycle];
      [self ensureCaptureDeadline];
    });
  }

  // When react attempts to change the frame on this view,
  // override that and apply our own measured frame and styles
  [self updateStyle];
  [self updateNodeVisibility];
  [self updateLifecycle];
}

#ifndef RCT_NEW_ARCH_ENABLED
- (void) reactSetFrame:(CGRect)frame
{
  [self hostBoundsDidChange:frame];
}
#endif

@end
