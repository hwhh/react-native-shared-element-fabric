//
//  RNSharedElementProgressHubComponentView.h
//  react-native-shared-element
//

#ifdef RCT_NEW_ARCH_ENABLED

#import <React/RCTViewComponentView.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * Hidden single-clock progress hub. Receives the animated nodePosition (one
 * Fabric commit per frame for the whole session) and fans it out through the
 * window registry to every RNSharedElementTransition engine registered under
 * the same hubId.
 */
@interface RNSharedElementProgressHubComponentView : RCTViewComponentView
@end

NS_ASSUME_NONNULL_END

#endif // RCT_NEW_ARCH_ENABLED
