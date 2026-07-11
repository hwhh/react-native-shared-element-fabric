//
//  RNSharedElementTransitionManager.m
//  react-native-shared-element
//

// Old-architecture only. Under Fabric (new arch) the component is provided by
// RNSharedElementTransitionComponentView (see RNSharedElementTransitionComponentView.mm)
// and the `configure` module method moves to RNSharedElementTransitionModule. This
// legacy RCTViewManager is compiled out entirely to avoid double-registering the
// "RNSharedElementTransition" component name.
#ifndef RCT_NEW_ARCH_ENABLED

#import <React/RCTBridge.h>
#import <React/RCTUIManager.h>
#import "RNSharedElementTransitionManager.h"
#import "RNSharedElementTransition.h"
#import "RNSharedElementNodeManager.h"
#import "RNSharedElementTypes.h"

@implementation RNSharedElementTransitionManager
{
  RNSharedElementNodeManager* _nodeManager;
}

RCT_EXPORT_MODULE(RNSharedElementTransition);

- (instancetype) init
{
  if ((self = [super init])) {
    _nodeManager = [[RNSharedElementNodeManager alloc]init];
  }
  return self;
}

- (UIView *)view
{
  return [[RNSharedElementTransition alloc] initWithNodeManager:_nodeManager];
}

- (dispatch_queue_t)methodQueue
{
  return self.bridge.uiManager.methodQueue;
}

- (RNSharedElementNode*) nodeFromJson:(NSDictionary*)json
{
  if (json == nil) return nil;
  NSNumber* nodeHandle = [json valueForKey:@"nodeHandle"];
  NSNumber* isParent = [json valueForKey:@"isParent"];
  // Treat the 0 sentinel (and nil/non-number/<=0) as an absent slot, matching the
  // JS wire contract and the Fabric guard. Without this we fabricate a bogus @0 node.
  if (![nodeHandle isKindOfClass:[NSNumber class]] || nodeHandle.integerValue <= 0) return nil;
  UIView *sourceView = [self.bridge.uiManager viewForReactTag:nodeHandle];
  return [_nodeManager acquire:nodeHandle view:sourceView isParent:[isParent boolValue]];
}

RCT_EXPORT_VIEW_PROPERTY(nodePosition, CGFloat);
RCT_EXPORT_VIEW_PROPERTY(animation, NSInteger);
RCT_EXPORT_VIEW_PROPERTY(resize, NSInteger);
RCT_EXPORT_VIEW_PROPERTY(align, NSInteger);
RCT_CUSTOM_VIEW_PROPERTY(startNode, NSObject, RNSharedElementTransition)
{
  view.startNode = [self nodeFromJson:[json valueForKey:@"node"]];
  view.startAncestor = [self nodeFromJson:[json valueForKey:@"ancestor"]];
}
RCT_CUSTOM_VIEW_PROPERTY(endNode, NSObject, RNSharedElementTransition)
{
  view.endNode = [self nodeFromJson:[json valueForKey:@"node"]];
  view.endAncestor = [self nodeFromJson:[json valueForKey:@"ancestor"]];
}
RCT_EXPORT_VIEW_PROPERTY(onMeasureNode, RCTDirectEventBlock);

+ (BOOL)requiresMainQueueSetup
{
  return YES;
}

@end

#endif // RCT_NEW_ARCH_ENABLED
