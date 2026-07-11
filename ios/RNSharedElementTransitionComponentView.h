//
//  RNSharedElementTransitionComponentView.h
//  react-native-shared-element
//
//  Fabric (new architecture) component view for the "RNSharedElementTransition"
//  component. Compiled only under the new architecture; on old arch the legacy
//  RNSharedElementTransitionManager (RCTViewManager) provides the component.
//

#ifdef RCT_NEW_ARCH_ENABLED

#import <UIKit/UIKit.h>
#import <React/RCTViewComponentView.h>

NS_ASSUME_NONNULL_BEGIN

@interface RNSharedElementTransitionComponentView : RCTViewComponentView

@end

NS_ASSUME_NONNULL_END

#endif // RCT_NEW_ARCH_ENABLED
