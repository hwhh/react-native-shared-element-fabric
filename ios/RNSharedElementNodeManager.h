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

/** Legacy/Paper compatibility. Fabric callers must use acquireKey:view:. */
- (RNSharedElementNode*) acquire:(NSNumber*) reactTag view:(UIView*)view isParent:(BOOL)isParent;
- (long) release:(RNSharedElementNode*) node;

@end

#endif
