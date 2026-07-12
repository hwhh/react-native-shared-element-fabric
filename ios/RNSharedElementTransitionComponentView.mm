//
//  RNSharedElementTransitionComponentView.mm
//  react-native-shared-element
//
//  Fabric (new architecture) component view. Wraps the arch-neutral
//  RNSharedElementTransition UIKit engine, feeds it codegen props, resolves
//  source views by react-tag through the Fabric component-view registry, and
//  emits the onMeasureNode direct event through the generated EventEmitter.
//

#ifdef RCT_NEW_ARCH_ENABLED

#import "RNSharedElementTransitionComponentView.h"

#import <react/renderer/components/RNSharedElementSpec/ComponentDescriptors.h>
#import <react/renderer/components/RNSharedElementSpec/EventEmitters.h>
#import <react/renderer/components/RNSharedElementSpec/Props.h>
#import <react/renderer/components/RNSharedElementSpec/RCTComponentViewHelpers.h>

#import <React/RCTFabricComponentsPlugins.h>
#import "RNSharedElementTransition.h"
#import "RNSharedElementNode.h"
#import "RNSharedElementNodeKey.h"
#import "RNSharedElementNodeManager.h"
#import "RNSharedElementRegistry.h"
#import "RNSharedElementTransitionModule.h"
#import "RNSharedElementTypes.h"

using namespace facebook::react;

// Slots into the applied-node bookkeeping arrays.
typedef NS_ENUM(NSInteger, RNSESlot) {
  RNSESlotStartNode = 0,
  RNSESlotStartAncestor = 1,
  RNSESlotEndNode = 2,
  RNSESlotEndAncestor = 3,
};

@interface RNSharedElementTransitionComponentView () <RCTRNSharedElementTransitionViewProtocol>
- (nullable UIView*)rnse_findViewWithTag:(NSInteger)tag inView:(nullable UIView*)view;
- (void)rnse_emitLifecyclePhase:(NSString*)phase reason:(NSString*)reason;
@end

@implementation RNSharedElementTransitionComponentView {
  RNSharedElementTransition* _transition;
  __weak RNSharedElementRegistry* _registry;

  // Last-applied composite identity per slot. updateProps runs for every
  // animated nodePosition frame, so unchanged endpoints must stay allocation-
  // free while every identity field remains observable when it does change.
  int _appliedHandle[4];
  int _appliedSurfaceId[4];
  int _appliedMountGeneration[4];
  BOOL _appliedIsParent[4];
  int _appliedAncestorSurfaceId[4];
  int _appliedAncestorHandle[4];
  int _appliedAncestorMountGeneration[4];
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<RNSharedElementTransitionComponentDescriptor>();
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    static const auto defaultProps = std::make_shared<const RNSharedElementTransitionProps>();
    _props = defaultProps;
    [self rnse_resetAppliedSlots];
  }
  return self;
}

- (void)rnse_resetAppliedSlot:(RNSESlot)slot
{
  _appliedHandle[slot] = -1;
  _appliedSurfaceId[slot] = -1;
  _appliedMountGeneration[slot] = -1;
  _appliedIsParent[slot] = NO;
  _appliedAncestorSurfaceId[slot] = -1;
  _appliedAncestorHandle[slot] = -1;
  _appliedAncestorMountGeneration[slot] = -1;
}

- (void)rnse_resetAppliedSlots
{
  for (int slot = 0; slot < 4; slot++) {
    [self rnse_resetAppliedSlot:(RNSESlot)slot];
  }
}

- (void)rnse_setupTransitionWithNodeManager:(RNSharedElementNodeManager*)nodeManager
{
  [self rnse_resetAppliedSlots];
  _transition = [[RNSharedElementTransition alloc] initWithNodeManager:nodeManager];
  // Fabric props arrive after construction. Start silently restored so the
  // first real transitionId cannot restore the constructor's synthetic
  // session 0 and emit a phantom lifecycle event.
  _transition.active = NO;
  _transition.frame = self.bounds;
  _transition.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

  __weak RNSharedElementTransitionComponentView* weakSelf = self;
  _transition.onMeasureNode = ^(NSDictionary* body) {
    [weakSelf rnse_emitMeasureNodeEvent:body];
  };
  _transition.onLifecycle = ^(NSString* phase, NSString* reason) {
    [weakSelf rnse_emitLifecyclePhase:phase reason:reason];
  };

  // contentView fills the component-view bounds; the engine then re-frames
  // itself to the overlay superview inside -updateStyle.
  self.contentView = _transition;
}

- (void)rnse_teardownTransition
{
  if (_transition == nil) return;
  _transition.onMeasureNode = nil;
  _transition.onLifecycle = nil;
  _transition.active = NO;
  _transition.startNode = nil;
  _transition.startAncestor = nil;
  _transition.endNode = nil;
  _transition.endAncestor = nil;
  [_transition removeFromSuperview];
  _transition = nil;
  self.contentView = nil;
  [self rnse_resetAppliedSlots];
}

- (void)rnse_ensureTransition
{
  RNSharedElementRegistry* registry = self.window == nil
    ? nil
    : [RNSharedElementRegistry registryForView:self create:YES];

  if (_registry != registry) {
    [self rnse_teardownTransition];
    _registry = registry;
  }
  if (_transition == nil && registry != nil) {
    [self rnse_setupTransitionWithNodeManager:registry.nodeManager];
  }
}

#pragma mark - React-tag resolution (Fabric)

// Load-bearing replacement for the old-arch [bridge.uiManager viewForReactTag:].
//
// Under Fabric, RCTComponentViewRegistry stamps every mounted component view's
// UIView.tag with its react tag (RCTComponentViewRegistry.mm: `view.tag = tag`).
// So we resolve a react tag by searching the window subtree for the view whose
// .tag matches — this needs NO surface presenter, which matters because under
// bridgeless RN the RCTBridgeProxy does not expose one. Runs on the main thread
// (updateProps always does) and only when a node handle actually changes, so the
// tree walk is infrequent, not per-frame.
- (nullable UIView*)rnse_resolveViewForTag:(int)tag
{
  if (tag <= 0) return nil;
  return [self rnse_findViewWithTag:(NSInteger)tag inView:self.window];
}

- (nullable UIView*)rnse_findViewWithTag:(NSInteger)tag inView:(nullable UIView*)view
{
  if (view == nil) return nil;
  if (view.tag == tag) return view;
  for (UIView* subview in view.subviews) {
    UIView* found = [self rnse_findViewWithTag:tag inView:subview];
    if (found != nil) return found;
  }
  return nil;
}

#pragma mark - Props

- (void)rnse_applyCurrentProps
{
  if (_transition == nil || !_props) return;
  const auto& currentProps = static_cast<const RNSharedElementTransitionProps&>(*_props);
  [self rnse_applyProps:currentProps];
}

- (void)rnse_applyProps:(const RNSharedElementTransitionProps&)newProps
{
  if (_transition == nil) return;

  // A session replacement first restores the old endpoint generation while its
  // identity is still intact. The new session is then installed inactive and is
  // activated only after all endpoint props below have been applied.
  BOOL sessionChanged = _transition.transitionId != (NSInteger)newProps.transitionId;
  if (sessionChanged && _transition.isActive) _transition.active = NO;
  _transition.transitionId = (NSInteger)newProps.transitionId;

  _transition.nodePosition = (CGFloat)newProps.nodePosition;
  _transition.animation = (RNSharedElementAnimation)newProps.animation;
  _transition.resize = (RNSharedElementResize)newProps.resize;
  _transition.align = (RNSharedElementAlign)newProps.align;

  [self rnse_applySlot:RNSESlotStartNode
                handle:(int)newProps.startNode.node.nodeHandle
             surfaceId:(int)newProps.startNode.node.surfaceId
       mountGeneration:(int)newProps.startNode.node.mountGeneration
              isParent:newProps.startNode.node.isParent
     ancestorSurfaceId:(int)newProps.startNode.ancestor.surfaceId
        ancestorHandle:(int)newProps.startNode.ancestor.nodeHandle
ancestorMountGeneration:(int)newProps.startNode.ancestor.mountGeneration];
  [self rnse_applySlot:RNSESlotStartAncestor
                handle:(int)newProps.startNode.ancestor.nodeHandle
             surfaceId:(int)newProps.startNode.ancestor.surfaceId
       mountGeneration:(int)newProps.startNode.ancestor.mountGeneration
              isParent:newProps.startNode.ancestor.isParent
     ancestorSurfaceId:0
        ancestorHandle:0
ancestorMountGeneration:0];
  [self rnse_applySlot:RNSESlotEndNode
                handle:(int)newProps.endNode.node.nodeHandle
             surfaceId:(int)newProps.endNode.node.surfaceId
       mountGeneration:(int)newProps.endNode.node.mountGeneration
              isParent:newProps.endNode.node.isParent
     ancestorSurfaceId:(int)newProps.endNode.ancestor.surfaceId
        ancestorHandle:(int)newProps.endNode.ancestor.nodeHandle
ancestorMountGeneration:(int)newProps.endNode.ancestor.mountGeneration];
  [self rnse_applySlot:RNSESlotEndAncestor
                handle:(int)newProps.endNode.ancestor.nodeHandle
             surfaceId:(int)newProps.endNode.ancestor.surfaceId
       mountGeneration:(int)newProps.endNode.ancestor.mountGeneration
              isParent:newProps.endNode.ancestor.isParent
     ancestorSurfaceId:0
        ancestorHandle:0
ancestorMountGeneration:0];
  _transition.active = newProps.active;
}

- (void)updateProps:(const Props::Shared&)props oldProps:(const Props::Shared&)oldProps
{
  const auto& newProps = static_cast<const RNSharedElementTransitionProps&>(*props);
  [self rnse_ensureTransition];
  [self rnse_applyProps:newProps];
  [super updateProps:props oldProps:oldProps];
}

// Mirrors old-arch nodeFromJson + view.startNode/... assignment. The engine's
// transition-item setter balances node refcounts (acquire bumps; assigning the
// same cached node releases the redundant acquire), so applying only on change
// keeps refcounts correct without per-frame registry lookups.
- (void)rnse_applySlot:(RNSESlot)slot
                handle:(int)handle
             surfaceId:(int)surfaceId
       mountGeneration:(int)mountGeneration
              isParent:(BOOL)isParent
     ancestorSurfaceId:(int)ancestorSurfaceId
        ancestorHandle:(int)ancestorHandle
ancestorMountGeneration:(int)ancestorMountGeneration
{
  if (handle == _appliedHandle[slot] &&
      surfaceId == _appliedSurfaceId[slot] &&
      mountGeneration == _appliedMountGeneration[slot] &&
      isParent == _appliedIsParent[slot] &&
      ancestorSurfaceId == _appliedAncestorSurfaceId[slot] &&
      ancestorHandle == _appliedAncestorHandle[slot] &&
      ancestorMountGeneration == _appliedAncestorMountGeneration[slot]) return;

  RNSharedElementNode* node = nil;
  if (handle > 0) { // 0 == absent sentinel (real react tags are always > 0)
    UIView* view;
    if (mountGeneration > 0) {
      view = [_registry resolveSurfaceId:surfaceId tag:handle generation:mountGeneration];
    } else {
      view = [self rnse_resolveViewForTag:handle];
    }
    if (view == nil) {
      // An identity replacement must detach the previous endpoint immediately,
      // even when its successor has not mounted yet. Keep the identity pending
      // so finalizeUpdates or the next animated frame retries it.
      [self rnse_assignNode:nil toSlot:slot];
      [self rnse_resetAppliedSlot:slot];
      return;
    }
    RNSharedElementNodeKey* nodeKey = [[RNSharedElementNodeKey alloc]
      initWithSurfaceId:(int32_t)surfaceId
      reactTag:(int32_t)handle
      mountGeneration:(int32_t)mountGeneration
      isParent:isParent
      ancestorSurfaceId:(int32_t)ancestorSurfaceId
      ancestorTag:(int32_t)ancestorHandle
      ancestorGeneration:(int32_t)ancestorMountGeneration];
    node = [_registry.nodeManager acquireKey:nodeKey view:view];
  }

  _appliedHandle[slot] = handle;
  _appliedSurfaceId[slot] = surfaceId;
  _appliedMountGeneration[slot] = mountGeneration;
  _appliedIsParent[slot] = isParent;
  _appliedAncestorSurfaceId[slot] = ancestorSurfaceId;
  _appliedAncestorHandle[slot] = ancestorHandle;
  _appliedAncestorMountGeneration[slot] = ancestorMountGeneration;

  [self rnse_assignNode:node toSlot:slot];
}

- (void)rnse_assignNode:(nullable RNSharedElementNode*)node toSlot:(RNSESlot)slot
{
  switch (slot) {
    case RNSESlotStartNode: _transition.startNode = node; break;
    case RNSESlotStartAncestor: _transition.startAncestor = node; break;
    case RNSESlotEndNode: _transition.endNode = node; break;
    case RNSESlotEndAncestor: _transition.endAncestor = node; break;
  }
}

#pragma mark - Layout / lifecycle

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self rnse_ensureTransition];
  [self rnse_applyCurrentProps];
  [_transition hostBoundsDidChange:self.bounds];
  [_transition hostDidFinalizeProps];
}

- (void)updateLayoutMetrics:(const LayoutMetrics&)layoutMetrics
           oldLayoutMetrics:(const LayoutMetrics&)oldLayoutMetrics
{
  [super updateLayoutMetrics:layoutMetrics oldLayoutMetrics:oldLayoutMetrics];
  [self rnse_ensureTransition];
  [_transition hostBoundsDidChange:self.bounds];
}

- (void)finalizeUpdates:(RNComponentViewUpdateMask)updateMask
{
  [super finalizeUpdates:updateMask];
  [self rnse_ensureTransition];
  [self rnse_applyCurrentProps];
  [_transition hostDidFinalizeProps];
}

- (void)prepareForRecycle
{
  [self rnse_teardownTransition];
  _registry = nil;
  [super prepareForRecycle];
}

- (void)invalidate
{
  [self rnse_teardownTransition];
  _registry = nil;
  [super invalidate];
}

#pragma mark - Events

- (void)rnse_emitMeasureNodeEvent:(NSDictionary*)body
{
  if (!_eventEmitter) return;
  auto emitter = std::static_pointer_cast<const RNSharedElementTransitionEventEmitter>(_eventEmitter);
  if (!emitter) return;

  NSDictionary* layout = body[@"layout"] ?: @{};
  NSDictionary* style = body[@"style"] ?: @{};
  NSString* node = body[@"node"];
  NSString* contentType = body[@"contentType"];

  RNSharedElementTransitionEventEmitter::OnMeasureNode event;
  event.node = std::string(node ? node.UTF8String : "");
  event.layout.x = [layout[@"x"] doubleValue];
  event.layout.y = [layout[@"y"] doubleValue];
  event.layout.width = [layout[@"width"] doubleValue];
  event.layout.height = [layout[@"height"] doubleValue];
  event.layout.visibleX = [layout[@"visibleX"] doubleValue];
  event.layout.visibleY = [layout[@"visibleY"] doubleValue];
  event.layout.visibleWidth = [layout[@"visibleWidth"] doubleValue];
  event.layout.visibleHeight = [layout[@"visibleHeight"] doubleValue];
  event.layout.contentX = [layout[@"contentX"] doubleValue];
  event.layout.contentY = [layout[@"contentY"] doubleValue];
  event.layout.contentWidth = [layout[@"contentWidth"] doubleValue];
  event.layout.contentHeight = [layout[@"contentHeight"] doubleValue];
  event.contentType = std::string(contentType ? contentType.UTF8String : "");
  event.style.borderRadius = [style[@"borderRadius"] doubleValue];

  emitter->onMeasureNode(std::move(event));
}

- (void)rnse_emitLifecyclePhase:(NSString*)phase reason:(NSString*)reason
{
  if (!_eventEmitter) return;
  auto emitter = std::static_pointer_cast<const RNSharedElementTransitionEventEmitter>(_eventEmitter);
  if (!emitter) return;

  RNSharedElementTransitionEventEmitter::OnLifecycle event;
  event.transitionId = (int)_transition.transitionId;
  event.phase = std::string(phase ? phase.UTF8String : "");
  event.reason = std::string(reason ? reason.UTF8String : "");
  event.startNode.nodeHandle = MAX(_appliedHandle[RNSESlotStartNode], 0);
  event.startNode.surfaceId = MAX(_appliedSurfaceId[RNSESlotStartNode], 0);
  event.startNode.mountGeneration = MAX(_appliedMountGeneration[RNSESlotStartNode], 0);
  event.endNode.nodeHandle = MAX(_appliedHandle[RNSESlotEndNode], 0);
  event.endNode.surfaceId = MAX(_appliedSurfaceId[RNSESlotEndNode], 0);
  event.endNode.mountGeneration = MAX(_appliedMountGeneration[RNSESlotEndNode], 0);

  emitter->onLifecycle(std::move(event));
}

@end

Class<RCTComponentViewProtocol> RNSharedElementTransitionCls(void)
{
  return RNSharedElementTransitionComponentView.class;
}

#endif // RCT_NEW_ARCH_ENABLED
