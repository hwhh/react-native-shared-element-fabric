//
//  RNSharedElementNodeManager.h
//  react-native-shared-element
//

#ifndef RNSharedElementNodeManager_h
#define RNSharedElementNodeManager_h

#import "RNSharedElementNode.h"

@interface RNSharedElementNodeManager : NSObject

// New arch: the Fabric component views are instantiated independently by the
// component-view registry (there is no shared RCTViewManager to hold a single
// manager). This shared instance reproduces the old-arch behavior where one
// manager de-dups nodes by reactTag across all transition views.
+ (instancetype)sharedInstance;

- (instancetype)init;
- (RNSharedElementNode*) acquire:(NSNumber*) reactTag view:(UIView*)view isParent:(BOOL)isParent;
- (long) release:(RNSharedElementNode*) node;

@end

#endif
