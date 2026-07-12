//
//  RNSharedElementTransition.h
//  react-native-shared-element
//

#ifndef RNSharedElementTransition_h
#define RNSharedElementTransition_h

#import <React/RCTView.h>
#import <UIKit/UIKit.h>
#import "RNSharedElementNodeManager.h"
#import "RNSharedElementDelegate.h"

@interface RNSharedElementTransition : UIView <RNSharedElementDelegate>

@property (nonatomic, assign) CGFloat nodePosition;
@property (nonatomic, assign) NSInteger transitionId;
@property (nonatomic, assign, getter=isActive) BOOL active;
@property (nonatomic, assign) RNSharedElementAnimation animation;
@property (nonatomic, assign) RNSharedElementResize resize;
@property (nonatomic, assign) RNSharedElementAlign align;
@property (nonatomic, strong) RNSharedElementNode* startNode;
@property (nonatomic, strong) RNSharedElementNode* startAncestor;
// NOTE: This is intentionally typed as a bare block (identical signature to
// RCTDirectEventBlock) so that both architectures can assign it:
//  - Old arch: the RCTViewManager exports it via RCT_EXPORT_VIEW_PROPERTY(onMeasureNode, RCTDirectEventBlock)
//  - New arch: the Fabric component view assigns a block that marshals the
//    NSDictionary into the generated EventEmitter struct.
@property (nonatomic, copy) void (^onMeasureNode)(NSDictionary *body);
@property (nonatomic, copy) void (^onLifecycle)(NSString *phase, NSString *reason);
@property (nonatomic, strong) RNSharedElementNode* endNode;
@property (nonatomic, strong) RNSharedElementNode* endAncestor;

- (instancetype)initWithNodeManager:(RNSharedElementNodeManager*)nodeManager;

// Arch-neutral entry points. On old arch these are called from the thin
// reactSetFrame:/didSetProps: overrides; on new arch they are called from the
// Fabric component view's updateLayoutMetrics:/finalizeUpdates:.
- (void)hostBoundsDidChange:(CGRect)bounds;
- (void)hostDidFinalizeProps;

@end

#endif
