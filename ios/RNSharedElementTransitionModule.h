//
//  RNSharedElementTransitionModule.h
//  react-native-shared-element
//
//  Standalone module hosting configure(). Frozen name "RNSharedElementTransitionModule"
//  (distinct from the "RNSharedElementTransition" component) to avoid any
//  component/module registry collision under Fabric.
//
//  Also acts as the component view's route to react-tag resolution: it captures
//  the surface presenter from its bridge (an RCTBridgeProxy under bridgeless) and
//  exposes it so RNSharedElementTransitionComponentView can call
//  findComponentViewWithTag_DO_NOT_USE_DEPRECATED:.
//

#import <React/RCTBridgeModule.h>

@interface RNSharedElementTransitionModule : NSObject <RCTBridgeModule>

// The captured surface presenter (id<RCTSurfacePresenterStub>), or nil if not yet
// available. Read on the main thread by the Fabric component view.
+ (id)sharedSurfacePresenter;

@end
