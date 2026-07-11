//
//  RNSharedElementTransitionManager.h
//  react-native-shared-element
//

#ifndef RNSharedElementTransitionManager_h
#define RNSharedElementTransitionManager_h

// Old-architecture only. Under Fabric (new arch) the component is provided by
// RNSharedElementTransitionComponentView and this legacy RCTViewManager must NOT
// register the same component name, so it is compiled out entirely.
#ifndef RCT_NEW_ARCH_ENABLED

#import <React/RCTViewManager.h>
#import <React/RCTBridgeModule.h>

@interface RNSharedElementTransitionManager : RCTViewManager <RCTBridgeModule>

@end

#endif // RCT_NEW_ARCH_ENABLED

#endif
