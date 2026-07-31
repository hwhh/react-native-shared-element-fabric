//
//  RNSharedElementProgressHubComponentView.mm
//  react-native-shared-element
//
//  Fabric component view for the RNSharedElementProgressHub component: the
//  single-clock progress fan-out. One hidden hub per transition session
//  receives the animated nodePosition — a single Fabric commit per frame —
//  and pushes it through the window registry directly into every
//  RNSharedElementTransition engine registered under the same hubId, instead
//  of every plane being its own animated component (one commit per plane per
//  frame).
//

#ifdef RCT_NEW_ARCH_ENABLED

#import "RNSharedElementProgressHubComponentView.h"

#include <string>

#include <react/renderer/componentregistry/ComponentDescriptorProvider.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/components/view/ViewProps.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>
#include <react/renderer/core/PropsParserContext.h>
#include <react/renderer/core/propsConversions.h>

#import <React/RCTFabricComponentsPlugins.h>

#import "RNSharedElementRegistry.h"

namespace facebook::react {

// Hand-written Fabric wire classes for the "RNSharedElementProgressHub"
// component name. Deliberately NOT the codegen artifacts: consumers
// regenerate codegen output at pod install, so a pod referencing the
// generated RNSharedElementProgressHub* classes would fail to compile against
// any consumer whose artifacts predate this component. The distinct
// RNSEProgressHubManual* class names can never collide with the (unused)
// generated classes once a consumer regenerates. The parsed prop names/types
// MUST stay in sync with src/specs/RNSharedElementProgressHubNativeComponent.ts.
class RNSEProgressHubManualProps final : public ViewProps {
 public:
  RNSEProgressHubManualProps() = default;
  RNSEProgressHubManualProps(
    const PropsParserContext &context,
    const RNSEProgressHubManualProps &sourceProps,
    const RawProps &rawProps)
    : ViewProps(context, sourceProps, rawProps),
      hubId(convertRawProp(context, rawProps, "hubId", sourceProps.hubId, {})),
      nodePosition(convertRawProp(
        context,
        rawProps,
        "nodePosition",
        sourceProps.nodePosition,
        {0.0f}))
  {}

  std::string hubId{};
  float nodePosition{0.0f};
};

extern const char RNSEProgressHubManualComponentName[];
const char RNSEProgressHubManualComponentName[] = "RNSharedElementProgressHub";

using RNSEProgressHubManualShadowNode = ConcreteViewShadowNode<
  RNSEProgressHubManualComponentName,
  RNSEProgressHubManualProps>;

class RNSEProgressHubManualComponentDescriptor final
  : public ConcreteComponentDescriptor<RNSEProgressHubManualShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
};

} // namespace facebook::react

using namespace facebook::react;

@implementation RNSharedElementProgressHubComponentView {
  RNSharedElementRegistry *_registry;
  std::string _appliedHubId;
  NSString *_hubIdString;
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<RNSEProgressHubManualComponentDescriptor>();
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if ((self = [super initWithFrame:frame])) {
    static const auto defaultProps = std::make_shared<const RNSEProgressHubManualProps>();
    _props = defaultProps;
    self.userInteractionEnabled = NO;
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
  }
  return self;
}

- (void)rnse_ensureRegistry
{
  // Same transient-detach policy as the transition component view: a nil
  // window is not a registry replacement.
  if (self.window == nil) return;
  RNSharedElementRegistry *registry =
    [RNSharedElementRegistry registryForView:self create:YES];
  if (_registry == registry) return;
  if (_registry != nil && _hubIdString != nil) {
    [_registry clearHubStateForHubId:_hubIdString];
  }
  _registry = registry;
}

- (void)rnse_publishCurrentPosition
{
  if (_registry == nil || _hubIdString == nil || !_props) return;
  const auto &props = static_cast<const RNSEProgressHubManualProps &>(*_props);
  [_registry publishHubNodePosition:(CGFloat)props.nodePosition
                           forHubId:_hubIdString];
}

- (void)rnse_teardownHub
{
  if (_registry != nil && _hubIdString != nil) {
    [_registry clearHubStateForHubId:_hubIdString];
  }
  _registry = nil;
  _appliedHubId.clear();
  _hubIdString = nil;
}

- (void)updateProps:(const Props::Shared &)props oldProps:(const Props::Shared &)oldProps
{
  const auto &newProps = static_cast<const RNSEProgressHubManualProps &>(*props);
  [self rnse_ensureRegistry];
  if (newProps.hubId != _appliedHubId) {
    // The previous group keeps its last position (registered engines simply
    // stop receiving ticks); only the retained last-position entry is dropped
    // so a future session under that id starts clean.
    if (_registry != nil && _hubIdString != nil) {
      [_registry clearHubStateForHubId:_hubIdString];
    }
    _appliedHubId = newProps.hubId;
    _hubIdString = _appliedHubId.empty()
      ? nil
      : [NSString stringWithUTF8String:_appliedHubId.c_str()];
  }
  // Publish unconditionally: engines de-duplicate identical positions, and
  // publishing also seeds the registry's last-position for late registrants.
  if (_registry != nil && _hubIdString != nil) {
    [_registry publishHubNodePosition:(CGFloat)newProps.nodePosition
                             forHubId:_hubIdString];
  }
  [super updateProps:props oldProps:oldProps];
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  [self rnse_ensureRegistry];
  [self rnse_publishCurrentPosition];
}

- (void)prepareForRecycle
{
  [self rnse_teardownHub];
  [super prepareForRecycle];
}

- (void)invalidate
{
  [self rnse_teardownHub];
  [super invalidate];
}

@end

Class<RCTComponentViewProtocol> RNSharedElementProgressHubCls(void)
{
  return RNSharedElementProgressHubComponentView.class;
}

#endif // RCT_NEW_ARCH_ENABLED
