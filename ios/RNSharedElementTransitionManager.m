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

- (RNSharedElementNode*)nodeFromJson:(NSDictionary*)json
                         ancestorJson:(NSDictionary*)ancestorJson
{
  if (![json isKindOfClass:[NSDictionary class]]) return nil;
  NSDictionary* ancestor = [ancestorJson isKindOfClass:[NSDictionary class]] ? ancestorJson : nil;
  NSNumber* nodeHandle = [json valueForKey:@"nodeHandle"];
  NSNumber* isParent = [json valueForKey:@"isParent"];
  // Treat the 0 sentinel (and nil/non-number/<=0) as an absent slot, matching the
  // JS wire contract and the Fabric guard. Without this we fabricate a bogus @0 node.
  if (![nodeHandle isKindOfClass:[NSNumber class]] || nodeHandle.integerValue <= 0) return nil;
  UIView *sourceView = [self.bridge.uiManager viewForReactTag:nodeHandle];
  if (sourceView == nil) return nil;

  NSNumber* ancestorHandle = [ancestor valueForKey:@"nodeHandle"];
  BOOL hasAncestor = [ancestorHandle isKindOfClass:[NSNumber class]] && ancestorHandle.integerValue > 0;
  RNSharedElementNodeKey* nodeKey = [[RNSharedElementNodeKey alloc]
    initWithSurfaceId:(int32_t)[[json valueForKey:@"surfaceId"] intValue]
    reactTag:(int32_t)nodeHandle.intValue
    mountGeneration:(int32_t)[[json valueForKey:@"mountGeneration"] intValue]
    isParent:[isParent boolValue]
    ancestorSurfaceId:hasAncestor ? (int32_t)[[ancestor valueForKey:@"surfaceId"] intValue] : 0
    ancestorTag:hasAncestor ? (int32_t)ancestorHandle.intValue : 0
    ancestorGeneration:hasAncestor ? (int32_t)[[ancestor valueForKey:@"mountGeneration"] intValue] : 0];
  return [_nodeManager acquireKey:nodeKey view:sourceView];
}

RCT_EXPORT_VIEW_PROPERTY(nodePosition, CGFloat);
RCT_EXPORT_VIEW_PROPERTY(animation, NSInteger);
RCT_EXPORT_VIEW_PROPERTY(resize, NSInteger);
RCT_EXPORT_VIEW_PROPERTY(align, NSInteger);
RCT_CUSTOM_VIEW_PROPERTY(startNode, NSObject, RNSharedElementTransition)
{
  NSDictionary* node = [json valueForKey:@"node"];
  NSDictionary* ancestor = [json valueForKey:@"ancestor"];
  view.startNode = [self nodeFromJson:node ancestorJson:ancestor];
  view.startAncestor = [self nodeFromJson:ancestor ancestorJson:nil];
}
RCT_CUSTOM_VIEW_PROPERTY(endNode, NSObject, RNSharedElementTransition)
{
  NSDictionary* node = [json valueForKey:@"node"];
  NSDictionary* ancestor = [json valueForKey:@"ancestor"];
  view.endNode = [self nodeFromJson:node ancestorJson:ancestor];
  view.endAncestor = [self nodeFromJson:ancestor ancestorJson:nil];
}
RCT_EXPORT_VIEW_PROPERTY(onMeasureNode, RCTDirectEventBlock);

+ (BOOL)requiresMainQueueSetup
{
  return YES;
}

@end

#endif // RCT_NEW_ARCH_ENABLED
