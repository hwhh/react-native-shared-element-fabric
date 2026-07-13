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
  return [self acquireKey:nodeKey view:view styleConfig:nil];
}

- (RNSharedElementNode*)acquireKey:(RNSharedElementNodeKey*)nodeKey
                              view:(UIView*)view
                       styleConfig:(NSDictionary<NSString*, id>*)styleConfig
{
  @synchronized(_items)
  {
    RNSharedElementNode* node = [_items objectForKey:nodeKey];
    if (node != nil) {
      node.refCount = node.refCount + 1;
      [node updateStyleConfig:styleConfig];
      return node;
    }
    node = [[RNSharedElementNode alloc]
      initWithKey:nodeKey
      view:view
      styleConfig:styleConfig];
    [_items setObject:node forKey:nodeKey];
    return node;
  }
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
