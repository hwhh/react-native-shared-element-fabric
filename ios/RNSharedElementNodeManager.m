//
//  RCTMagicMoveCloneDataManager.m
//  react-native-shared-element
//

#import <UIKit/UIKit.h>
#import "RNSharedElementNodeManager.h"

@implementation RNSharedElementNodeManager
{
  NSMutableDictionary<RNSharedElementNodeKey*, RNSharedElementNode*>* _items;
}

- (instancetype)init
{
  if ((self = [super init])) {
    _items = [[NSMutableDictionary alloc] init];
  }
  return self;
}

- (RNSharedElementNode*)acquireKey:(RNSharedElementNodeKey*)nodeKey view:(UIView*)view
{
  @synchronized(_items)
  {
    RNSharedElementNode* node = [_items objectForKey:nodeKey];
    if (node != nil) {
      node.refCount = node.refCount + 1;
      return node;
    }
    node = [[RNSharedElementNode alloc]initWithKey:nodeKey view:view];
    [_items setObject:node forKey:nodeKey];
    return node;
  }
}

- (RNSharedElementNode*)acquire:(NSNumber*)reactTag view:(UIView*)view isParent:(BOOL)isParent
{
  RNSharedElementNodeKey* nodeKey = [[RNSharedElementNodeKey alloc]
    initWithSurfaceId:0
    reactTag:(int32_t)reactTag.intValue
    mountGeneration:0
    isParent:isParent
    ancestorSurfaceId:0
    ancestorTag:0
    ancestorGeneration:0];
  return [self acquireKey:nodeKey view:view];
}

- (long) release:(RNSharedElementNode*) node
{
  @synchronized(_items)
  {
    node.refCount = node.refCount - 1;
    if (node.refCount == 0) {
      RNSharedElementNode* dictItem = [_items objectForKey:node.nodeKey];
      if (dictItem == node) {
        [_items removeObjectForKey:node.nodeKey];
      }
    }
    return node.refCount;
  }
}

@end
