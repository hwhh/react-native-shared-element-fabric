//
//  RNSharedElementNodeManager.h
//  react-native-shared-element
//

#ifndef RNSharedElementNodeManager_h
#define RNSharedElementNodeManager_h

#import "RNSharedElementNode.h"

@interface RNSharedElementNodeManager : NSObject

- (instancetype)init;
- (RNSharedElementNode*)acquireKey:(RNSharedElementNodeKey*)nodeKey view:(UIView*)view;
- (RNSharedElementNode*)acquireKey:(RNSharedElementNodeKey*)nodeKey
                              view:(UIView*)view
                       styleConfig:(NSDictionary<NSString*, id>*)styleConfig;
- (long) release:(RNSharedElementNode*) node;

@end

#endif
