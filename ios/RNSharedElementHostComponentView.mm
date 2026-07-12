#ifdef RCT_NEW_ARCH_ENABLED

#import "RNSharedElementHostComponentView.h"

#import <react/renderer/components/RNSharedElementSpec/ComponentDescriptors.h>
#import <react/renderer/components/RNSharedElementSpec/EventEmitters.h>
#import <react/renderer/components/RNSharedElementSpec/Props.h>
#import <react/renderer/components/RNSharedElementSpec/RCTComponentViewHelpers.h>

#import <React/RCTFabricComponentsPlugins.h>

#import "RNSharedElementRegistry.h"

using namespace facebook::react;

@interface RNSharedElementHostComponentView () <RCTRNSharedElementHostViewProtocol>
@end

@implementation RNSharedElementHostComponentView {
  __weak RNSharedElementRegistry *_registry;
  int32_t _registeredSurfaceId;
  int32_t _registeredTag;
  int32_t _mountGeneration;
  BOOL _didEmitRegistration;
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
  }
  return self;
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self rnse_unregister];
  [self rnse_registerIfPossible];
}

- (void)updateEventEmitter:(const EventEmitter::Shared &)eventEmitter
{
  const BOOL didChangeTarget = _eventEmitter != eventEmitter;
  if (didChangeTarget) [self rnse_unregister];
  [super updateEventEmitter:eventEmitter];
  _didEmitRegistration = NO;
  [self rnse_registerIfPossible];
  [self rnse_emitRegistrationIfPossible];
}

- (void)finalizeUpdates:(RNComponentViewUpdateMask)updateMask
{
  [super finalizeUpdates:updateMask];
  [self rnse_registerIfPossible];
  [self rnse_emitRegistrationIfPossible];
}

- (void)prepareForRecycle
{
  [self rnse_unregister];
  [super prepareForRecycle];
}

- (void)invalidate
{
  [self rnse_unregister];
  [super invalidate];
}

- (void)rnse_registerIfPossible
{
  if (_mountGeneration != 0 || self.window == nil || self.tag <= 0 || !_eventEmitter) return;
  const auto &eventTarget = _eventEmitter->getEventTarget();
  if (!eventTarget) return;

  RNSharedElementRegistry *registry = [RNSharedElementRegistry registryForView:self create:YES];
  if (registry == nil) return;

  _registeredSurfaceId = (int32_t)eventTarget->getSurfaceId();
  _registeredTag = (int32_t)self.tag;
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
