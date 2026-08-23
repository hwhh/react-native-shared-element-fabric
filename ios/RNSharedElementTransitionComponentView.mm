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

#include <string>
#include <type_traits>
#include <utility>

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
#import "RNSharedElementTypes.h"

using namespace facebook::react;

// Slots into the applied-node bookkeeping arrays.
typedef NS_ENUM(NSInteger, RNSESlot) {
  RNSESlotStartNode = 0,
  RNSESlotStartAncestor = 1,
  RNSESlotEndNode = 2,
  RNSESlotEndAncestor = 3,
};

static NSDictionary<NSString*, id>* RNSEStyleConfigFromJSON(
  const std::string& json)
{
  if (json.empty()) return nil;
  NSData* data = [NSData dataWithBytes:json.data() length:json.size()];
  id value = [NSJSONSerialization JSONObjectWithData:data
                                             options:0
                                               error:nil];
  return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

/**
 * Compile-time detection of the hubId field on the generated props class.
 * Consumers regenerate codegen artifacts at pod install; against PRE-hub
 * artifacts (no hubId member) the primary template is selected, hub mode is
 * dormant, and the per-plane nodePosition path behaves exactly as before.
 */
template <typename T, typename = void>
struct RNSEHubIdAccessor {
  static const std::string* get(const T&) { return nullptr; }
};
template <typename T>
struct RNSEHubIdAccessor<T, std::void_t<decltype(std::declval<T>().hubId)>> {
  static const std::string* get(const T& props) { return &props.hubId; }
};

static const std::string& RNSEHubIdFromProps(
  const RNSharedElementTransitionProps& props)
{
  static const std::string empty;
  const std::string* hubId =
    RNSEHubIdAccessor<RNSharedElementTransitionProps>::get(props);
  return hubId != nullptr ? *hubId : empty;
}

@interface RNSharedElementTransitionComponentView () <RCTRNSharedElementTransitionViewProtocol>
- (nullable UIView*)rnse_findViewWithTag:(NSInteger)tag inView:(nullable UIView*)view;
- (void)rnse_emitLifecyclePhase:(NSString*)phase reason:(NSString*)reason;
@end

@implementation RNSharedElementTransitionComponentView {
  RNSharedElementTransition* _transition;
  RNSharedElementRegistry* _registry;

  // Last-applied composite identity per slot. updateProps runs for every
  // animated nodePosition frame, so unchanged endpoints must stay allocation-
  // free while every identity field remains observable when it does change.
  int _appliedHandle[4];
  int _appliedSurfaceId[4];
  int _appliedMountGeneration[4];
  BOOL _appliedIsParent[4];
  int _appliedCaptureMode[4];
  int _appliedHierarchyCapturePixelBudget[4];
  int _appliedAncestorSurfaceId[4];
  int _appliedAncestorHandle[4];
  int _appliedAncestorMountGeneration[4];
  std::string _appliedNodeStyle[4];

  // Single-clock fan-out membership. While joined, the hub owns the engine's
  // nodePosition and the (static) nodePosition prop is deliberately ignored.
  std::string _appliedHubId;
  NSString* _hubIdString;
  BOOL _hubJoined;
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
    // The Fabric host is absolute-fill and contains a sparse transition
    // renderer. An opaque host with a clear background leaves undefined tiles
    // in simulator recordings and can flash black on real compositors.
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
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
  _appliedCaptureMode[slot] = -1;
  _appliedHierarchyCapturePixelBudget[slot] = -1;
  _appliedAncestorSurfaceId[slot] = -1;
  _appliedAncestorHandle[slot] = -1;
  _appliedAncestorMountGeneration[slot] = -1;
  _appliedNodeStyle[slot].clear();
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

  // A rebuilt engine re-joins its previously applied hub (registration is
  // per-engine, and teardown always leaves).
  [self rnse_joinHubIfNeeded];
}

- (void)rnse_teardownTransition
{
  if (_transition == nil) return;
  // The hub tables hold the ENGINE (weakly); explicitly leave before the
  // engine is discarded so a recycled component view can never receive
  // hub ticks for a session it no longer renders.
  [self rnse_leaveHub];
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
  // Fabric can transiently detach a component view while moving native-stack
  // scenes. A nil window is not a registry replacement: keep the engine, node
  // leases, and capture session intact until the view either joins a different
  // window or is explicitly recycled/invalidated.
  if (self.window == nil) return;

  RNSharedElementRegistry* registry =
    [RNSharedElementRegistry registryForView:self create:YES];

  if (_registry != registry) {
    [self rnse_teardownTransition];
    _registry = registry;
  }
  if (_transition == nil && registry != nil) {
    [self rnse_setupTransitionWithNodeManager:registry.nodeManager];
  }
}

#pragma mark - React-tag resolution (Fabric)

// Compatibility fallback for public nodeFromRef() handles, whose generation is
// zero because an arbitrary native ref is not an RNSharedElementHost. Modern
// SharedElement endpoints use the exact window registry and never walk the
// hierarchy. This fallback runs only when such a handle changes, never per frame.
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

- (void)rnse_joinHubIfNeeded
{
  if (_hubJoined || _hubIdString == nil || _transition == nil || _registry == nil) return;
  [_registry registerTransition:_transition forHubId:_hubIdString];
  _hubJoined = YES;
}

- (void)rnse_leaveHub
{
  if (!_hubJoined) return;
  if (_hubIdString != nil && _transition != nil && _registry != nil) {
    [_registry unregisterTransition:_transition forHubId:_hubIdString];
  }
  _hubJoined = NO;
}

- (void)rnse_applyHubId:(const std::string&)hubId
{
  if (hubId == _appliedHubId) {
    // Same group; (re-)join covers a rebuilt engine or a later-arriving
    // registry after transient window detachment.
    [self rnse_joinHubIfNeeded];
    return;
  }
  [self rnse_leaveHub];
  _appliedHubId = hubId;
  _hubIdString = hubId.empty()
    ? nil
    : [NSString stringWithUTF8String:hubId.c_str()];
  [self rnse_joinHubIfNeeded];
}

- (void)rnse_applyProps:(const RNSharedElementTransitionProps&)newProps
{
  if (_transition == nil) return;

  // Deactivate before mutating any identity whenever the old active session is
  // ending. This restores its own endpoint generation and emits its lifecycle
  // payload before either a replacement session or inactive props are applied.
  // Retention is applied first so deactivation uses the requested memory policy.
  _transition.retainCapture = newProps.retainCapture;
  _transition.refreshRetainedEnd = newProps.refreshRetainedEnd;
  _transition.concealStart = newProps.concealStart;
  _transition.concealEnd = newProps.concealEnd;
  BOOL sessionChanged = _transition.transitionId != (NSInteger)newProps.transitionId;
  BOOL shouldDeactivate =
    _transition.isActive && (sessionChanged || !newProps.active);
  if (shouldDeactivate) _transition.active = NO;
  _transition.transitionId = (NSInteger)newProps.transitionId;

  [self rnse_applyHubId:RNSEHubIdFromProps(newProps)];
  // While a hub drives this engine, the (static) nodePosition prop must not
  // clobber hub-published positions — full prop applications can run
  // mid-flight (finalizeUpdates, window moves, unrelated prop changes).
  if (!_hubJoined) {
    _transition.nodePosition = (CGFloat)newProps.nodePosition;
  }
  [_transition setAnimation:(RNSharedElementAnimation)newProps.animation
                moveContent:(RNSharedElementMoveContent)newProps.moveContent];
  _transition.resize = (RNSharedElementResize)newProps.resize;
  _transition.align = (RNSharedElementAlign)newProps.align;
  [_transition setStartNodeConfigured:newProps.startNode.node.nodeHandle > 0
                    endNodeConfigured:newProps.endNode.node.nodeHandle > 0];

  [self rnse_applySlot:RNSESlotStartNode
                handle:(int)newProps.startNode.node.nodeHandle
             surfaceId:(int)newProps.startNode.node.surfaceId
       mountGeneration:(int)newProps.startNode.node.mountGeneration
              isParent:newProps.startNode.node.isParent
           captureMode:(int)newProps.startNode.node.captureMode
hierarchyCapturePixelBudget:(int)newProps.startNode.node.hierarchyCapturePixelBudget
              nodeStyle:newProps.startNode.node.nodeStyle
     ancestorSurfaceId:(int)newProps.startNode.ancestor.surfaceId
        ancestorHandle:(int)newProps.startNode.ancestor.nodeHandle
ancestorMountGeneration:(int)newProps.startNode.ancestor.mountGeneration];
  [self rnse_applySlot:RNSESlotStartAncestor
                handle:(int)newProps.startNode.ancestor.nodeHandle
             surfaceId:(int)newProps.startNode.ancestor.surfaceId
       mountGeneration:(int)newProps.startNode.ancestor.mountGeneration
              isParent:newProps.startNode.ancestor.isParent
           captureMode:(int)newProps.startNode.ancestor.captureMode
hierarchyCapturePixelBudget:(int)newProps.startNode.ancestor.hierarchyCapturePixelBudget
              nodeStyle:newProps.startNode.ancestor.nodeStyle
     ancestorSurfaceId:0
        ancestorHandle:0
ancestorMountGeneration:0];
  [self rnse_applySlot:RNSESlotEndNode
                handle:(int)newProps.endNode.node.nodeHandle
             surfaceId:(int)newProps.endNode.node.surfaceId
       mountGeneration:(int)newProps.endNode.node.mountGeneration
              isParent:newProps.endNode.node.isParent
           captureMode:(int)newProps.endNode.node.captureMode
hierarchyCapturePixelBudget:(int)newProps.endNode.node.hierarchyCapturePixelBudget
              nodeStyle:newProps.endNode.node.nodeStyle
     ancestorSurfaceId:(int)newProps.endNode.ancestor.surfaceId
        ancestorHandle:(int)newProps.endNode.ancestor.nodeHandle
ancestorMountGeneration:(int)newProps.endNode.ancestor.mountGeneration];
  [self rnse_applySlot:RNSESlotEndAncestor
                handle:(int)newProps.endNode.ancestor.nodeHandle
             surfaceId:(int)newProps.endNode.ancestor.surfaceId
       mountGeneration:(int)newProps.endNode.ancestor.mountGeneration
              isParent:newProps.endNode.ancestor.isParent
           captureMode:(int)newProps.endNode.ancestor.captureMode
hierarchyCapturePixelBudget:(int)newProps.endNode.ancestor.hierarchyCapturePixelBudget
              nodeStyle:newProps.endNode.ancestor.nodeStyle
     ancestorSurfaceId:0
        ancestorHandle:0
ancestorMountGeneration:0];
  _transition.active = newProps.active;
}

template <typename TEndpoint>
static bool RNSEEndpointPropsEqual(const TEndpoint& a, const TEndpoint& b)
{
  return a.node.nodeHandle == b.node.nodeHandle &&
    a.node.surfaceId == b.node.surfaceId &&
    a.node.mountGeneration == b.node.mountGeneration &&
    a.node.isParent == b.node.isParent &&
    a.node.captureMode == b.node.captureMode &&
    a.node.hierarchyCapturePixelBudget == b.node.hierarchyCapturePixelBudget &&
    a.node.nodeStyle == b.node.nodeStyle &&
    a.ancestor.nodeHandle == b.ancestor.nodeHandle &&
    a.ancestor.surfaceId == b.ancestor.surfaceId &&
    a.ancestor.mountGeneration == b.ancestor.mountGeneration &&
    a.ancestor.isParent == b.ancestor.isParent &&
    a.ancestor.captureMode == b.ancestor.captureMode &&
    a.ancestor.hierarchyCapturePixelBudget ==
      b.ancestor.hierarchyCapturePixelBudget &&
    a.ancestor.nodeStyle == b.ancestor.nodeStyle;
}

/**
 * True when the ONLY change between prop generations is nodePosition — the
 * animated-progress case, which is every frame of every flight and drag.
 * Diffed against oldProps (not cached state) so a missed field can only cost
 * the fast path, never drop a real prop change.
 */
static bool RNSEOnlyNodePositionChanged(
  const RNSharedElementTransitionProps& a,
  const RNSharedElementTransitionProps& b)
{
  return a.transitionId == b.transitionId &&
    a.active == b.active &&
    a.animation == b.animation &&
    a.moveContent == b.moveContent &&
    a.resize == b.resize &&
    a.align == b.align &&
    a.retainCapture == b.retainCapture &&
    a.refreshRetainedEnd == b.refreshRetainedEnd &&
    a.concealStart == b.concealStart &&
    a.concealEnd == b.concealEnd &&
    RNSEHubIdFromProps(a) == RNSEHubIdFromProps(b) &&
    RNSEEndpointPropsEqual(a.startNode, b.startNode) &&
    RNSEEndpointPropsEqual(a.endNode, b.endNode);
}

- (void)updateProps:(const Props::Shared&)props oldProps:(const Props::Shared&)oldProps
{
  const auto& newProps = static_cast<const RNSharedElementTransitionProps&>(*props);
  [self rnse_ensureTransition];
  if (oldProps != nullptr && _transition != nil) {
    const auto& previous = static_cast<const RNSharedElementTransitionProps&>(*oldProps);
    if (RNSEOnlyNodePositionChanged(newProps, previous)) {
      // ~60 objc setter calls + string/struct compares skipped per plane per
      // frame on the main thread, for the common animated-progress commit.
      // In hub mode the hub owns the engine's position; skip the write.
      if (!_hubJoined) {
        _transition.nodePosition = (CGFloat)newProps.nodePosition;
      }
      [super updateProps:props oldProps:oldProps];
      return;
    }
  }
  [self rnse_applyProps:newProps];
  [super updateProps:props oldProps:oldProps];
}

// The engine's transition-item setter balances node refcounts (acquire bumps;
// assigning the same cached node releases the redundant acquire), so applying
// only on change keeps refcounts correct without per-frame registry lookups.
- (void)rnse_applySlot:(RNSESlot)slot
                handle:(int)handle
             surfaceId:(int)surfaceId
       mountGeneration:(int)mountGeneration
              isParent:(BOOL)isParent
           captureMode:(int)captureMode
hierarchyCapturePixelBudget:(int)hierarchyCapturePixelBudget
              nodeStyle:(const std::string&)nodeStyle
     ancestorSurfaceId:(int)ancestorSurfaceId
        ancestorHandle:(int)ancestorHandle
ancestorMountGeneration:(int)ancestorMountGeneration
{
  if (handle == _appliedHandle[slot] &&
      surfaceId == _appliedSurfaceId[slot] &&
      mountGeneration == _appliedMountGeneration[slot] &&
      isParent == _appliedIsParent[slot] &&
      captureMode == _appliedCaptureMode[slot] &&
      hierarchyCapturePixelBudget ==
        _appliedHierarchyCapturePixelBudget[slot] &&
      nodeStyle == _appliedNodeStyle[slot] &&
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
      captureMode:(RNSharedElementCaptureMode)captureMode
      hierarchyCapturePixelBudget:(int32_t)hierarchyCapturePixelBudget
      ancestorSurfaceId:(int32_t)ancestorSurfaceId
      ancestorTag:(int32_t)ancestorHandle
      ancestorGeneration:(int32_t)ancestorMountGeneration];
    NSDictionary<NSString*, id>* styleConfig = RNSEStyleConfigFromJSON(nodeStyle);
    node = [_registry.nodeManager acquireKey:nodeKey
                                        view:view
                                 styleConfig:styleConfig];
  }

  _appliedHandle[slot] = handle;
  _appliedSurfaceId[slot] = surfaceId;
  _appliedMountGeneration[slot] = mountGeneration;
  _appliedIsParent[slot] = isParent;
  _appliedCaptureMode[slot] = captureMode;
  _appliedHierarchyCapturePixelBudget[slot] = hierarchyCapturePixelBudget;
  _appliedNodeStyle[slot] = nodeStyle;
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
  _appliedHubId.clear();
  _hubIdString = nil;
  [super prepareForRecycle];
}

- (void)invalidate
{
  [self rnse_teardownTransition];
  _registry = nil;
  _appliedHubId.clear();
  _hubIdString = nil;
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
