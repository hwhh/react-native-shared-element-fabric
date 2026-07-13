//
//  RNSharedElementTransitionModule.h
//  react-native-shared-element
//
//  Standalone module hosting configure(). Frozen name "RNSharedElementTransitionModule"
//  (distinct from the "RNSharedElementTransition" component) to avoid any
//  component/module registry collision under Fabric.
//

#import <React/RCTBridgeModule.h>

@interface RNSharedElementTransitionModule : NSObject <RCTBridgeModule>
@end
