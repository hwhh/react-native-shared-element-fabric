#ifdef RCT_NEW_ARCH_ENABLED

#import "RNSharedElementHostComponentView.h"

#import <react/renderer/components/RNSharedElementSpec/ComponentDescriptors.h>
#import <react/renderer/components/RNSharedElementSpec/EventEmitters.h>
#import <react/renderer/components/RNSharedElementSpec/Props.h>
#import <react/renderer/components/RNSharedElementSpec/RCTComponentViewHelpers.h>

#import <React/RCTFabricComponentsPlugins.h>
#import <QuartzCore/QuartzCore.h>

#import "RNSharedElementRegistry.h"

using namespace facebook::react;

static void RNSharedElementSetOpacityWithoutActions(
  CALayer *layer,
  CGFloat opacity)
{
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  layer.opacity = (float)opacity;
  [CATransaction commit];
}

@interface RNSharedElementHostComponentView () <RCTRNSharedElementHostViewProtocol>
- (id)rnse_acquireVisibilityLease;
- (void)rnse_releaseVisibilityLease:(id)token;
- (void)rnse_clearVisibilityLeases;
- (CGFloat)rnse_requestedOpacity;
- (void)rnse_emitUnavailableIfPossible;
@end

@implementation RNSharedElementHostComponentView {
  __weak RNSharedElementRegistry *_registry;
  int32_t _registeredSurfaceId;
  int32_t _registeredTag;
  int32_t _mountGeneration;
  BOOL _didEmitRegistration;
  NSUInteger _visibilityLeaseCount;
  // Bumped by every recycle/invalidate. Each acquire hands out this value as
  // an owner token; a release only takes effect while its token still
  // matches, so a node whose token predates a recycle cannot un-hide/decrement
  // a lease a different node has legitimately acquired on this (reused) view
  // since then.
  NSUInteger _visibilityLeaseGeneration;
  BOOL _requestedHidden;
  CGFloat _requestedOpacity;
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<RNSharedElementHostComponentDescriptor>();
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if ((self = [super initWithFrame:frame])) {
    static const auto defaultProps = std::make_shared<const RNSharedElementHostProps>();
    _props = defaultProps;
    _requestedHidden = self.hidden;
    _requestedOpacity = self.layer.opacity;
  }
  return self;
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if (self.window == nil) {
    // A Fabric mount transaction may temporarily detach and reinsert the same
    // component view. Attachment controls availability; it is not a new mount
    // identity. Keep both its generation and any active visibility lease until
    // recycle/invalidation; the transition item still owns that lease.
    [self rnse_emitUnavailableIfPossible];
    return;
  }
  [self rnse_registerIfPossible];
  [self rnse_emitRegistrationIfPossible];
}

- (void)updateEventEmitter:(const EventEmitter::Shared &)eventEmitter
{
  const BOOL didChangeTarget = _eventEmitter != eventEmitter;
  // EventEmitter replacement is not view replacement. Re-publish the same
  // identity to the new target without creating a transient unavailable node.
  if (didChangeTarget) _didEmitRegistration = NO;
  [super updateEventEmitter:eventEmitter];
  [self rnse_registerIfPossible];
  [self rnse_emitRegistrationIfPossible];
}

- (void)finalizeUpdates:(RNComponentViewUpdateMask)updateMask
{
  [super finalizeUpdates:updateMask];
  if (_visibilityLeaseCount > 0) {
    [super setHidden:YES];
    RNSharedElementSetOpacityWithoutActions(self.layer, 0.0f);
  }
  [self rnse_registerIfPossible];
  [self rnse_emitRegistrationIfPossible];
}

- (void)updateProps:(const Props::Shared &)props
           oldProps:(const Props::Shared &)oldProps
{
  [super updateProps:props oldProps:oldProps];
  const auto &newViewProps =
    static_cast<const RNSharedElementHostProps &>(*props);
  _requestedOpacity = (CGFloat)newViewProps.opacity;
  if (_visibilityLeaseCount > 0) {
    RNSharedElementSetOpacityWithoutActions(self.layer, 0.0f);
  }
}

- (void)prepareForRecycle
{
  [self rnse_clearVisibilityLeases];
  [self rnse_unregister];
  [super prepareForRecycle];
  _requestedHidden = [super isHidden];
  _requestedOpacity = self.layer.opacity;
}

- (void)invalidate
{
  [self rnse_clearVisibilityLeases];
  [self rnse_unregister];
  [super invalidate];
}

- (void)setHidden:(BOOL)hidden
{
  _requestedHidden = hidden;
  [super setHidden:_visibilityLeaseCount > 0 ? YES : hidden];
}

- (id)rnse_acquireVisibilityLease
{
  _visibilityLeaseCount++;
  if (_visibilityLeaseCount == 1) {
    _requestedHidden = [super isHidden];
    _requestedOpacity = self.layer.opacity;
    [super setHidden:YES];
    RNSharedElementSetOpacityWithoutActions(self.layer, 0.0f);
  }
  return @(_visibilityLeaseGeneration);
}

- (void)rnse_releaseVisibilityLease:(id)token
{
  if (_visibilityLeaseCount == 0) return;
  // A stale token (minted before the last rnse_clearVisibilityLeases) no
  // longer owns a lease on this view identity — that call already restored
  // visibility for its generation, and the count since then belongs to
  // whatever legitimately acquired afterward. Applying a stale release here
  // would decrement/un-hide a lease a DIFFERENT node currently holds.
  if (![token isKindOfClass:[NSNumber class]] ||
      ((NSNumber *)token).unsignedIntegerValue != _visibilityLeaseGeneration) {
    return;
  }
  _visibilityLeaseCount--;
  if (_visibilityLeaseCount == 0) {
    [super setHidden:_requestedHidden];
    RNSharedElementSetOpacityWithoutActions(self.layer, _requestedOpacity);
  }
}

- (void)rnse_clearVisibilityLeases
{
  // Always bump so any lease token issued up to this point is provably stale
  // afterward, even if this generation's count happens to already be zero.
  _visibilityLeaseGeneration++;
  if (_visibilityLeaseCount == 0) return;
  _visibilityLeaseCount = 0;
  [super setHidden:_requestedHidden];
  RNSharedElementSetOpacityWithoutActions(self.layer, _requestedOpacity);
}

- (CGFloat)rnse_requestedOpacity
{
  return _requestedOpacity;
}

- (void)rnse_registerIfPossible
{
  if (self.window == nil || self.tag <= 0 || !_eventEmitter) return;
  const auto &eventTarget = _eventEmitter->getEventTarget();
  if (!eventTarget) return;

  RNSharedElementRegistry *registry = [RNSharedElementRegistry registryForView:self create:YES];
  if (registry == nil) return;

  const int32_t surfaceId = (int32_t)eventTarget->getSurfaceId();
  const int32_t tag = (int32_t)self.tag;
  if (_mountGeneration != 0) {
    if (_registry == registry &&
        _registeredSurfaceId == surfaceId &&
        _registeredTag == tag) return;
    // A real registry/surface/tag change is a new identity. Transient window
    // detachment and EventEmitter replacement deliberately do not reach here.
    [self rnse_unregister];
  }

  _registeredSurfaceId = surfaceId;
  _registeredTag = tag;
  _mountGeneration = [registry registerView:self
                                  surfaceId:_registeredSurfaceId
                                        tag:_registeredTag];
  _registry = registry;
  _didEmitRegistration = NO;
  [self rnse_emitRegistrationIfPossible];
}

- (void)rnse_unregister
{
  if (_mountGeneration == 0) return;
  [self rnse_clearVisibilityLeases];
  [self rnse_emitUnavailableIfPossible];
  [_registry unregisterView:self
                  surfaceId:_registeredSurfaceId
                        tag:_registeredTag
                 generation:_mountGeneration];
  _registry = nil;
  _registeredSurfaceId = 0;
  _registeredTag = 0;
  _mountGeneration = 0;
  _didEmitRegistration = NO;
}

- (void)rnse_emitUnavailableIfPossible
{
  if (!_didEmitRegistration) return;
  if (_eventEmitter) {
    auto emitter = std::static_pointer_cast<const RNSharedElementHostEventEmitter>(_eventEmitter);
    if (emitter) {
      RNSharedElementHostEventEmitter::OnSharedElementNode event;
      event.nodeHandle = 0;
      event.surfaceId = 0;
      event.mountGeneration = 0;
      emitter->onSharedElementNode(std::move(event));
    }
  }
  _didEmitRegistration = NO;
}

- (void)rnse_emitRegistrationIfPossible
{
  if (_didEmitRegistration || _mountGeneration == 0 || !_eventEmitter) return;
  auto emitter = std::static_pointer_cast<const RNSharedElementHostEventEmitter>(_eventEmitter);
  if (!emitter) return;

  RNSharedElementHostEventEmitter::OnSharedElementNode event;
  event.nodeHandle = _registeredTag;
  event.surfaceId = _registeredSurfaceId;
  event.mountGeneration = _mountGeneration;
  emitter->onSharedElementNode(std::move(event));
  _didEmitRegistration = YES;
}

@end

Class<RCTComponentViewProtocol> RNSharedElementHostCls(void)
{
  return RNSharedElementHostComponentView.class;
}

#endif
