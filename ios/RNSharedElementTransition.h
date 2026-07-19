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
@property (nonatomic, assign) BOOL retainCapture;
@property (nonatomic, assign) BOOL refreshRetainedEnd;
@property (nonatomic, assign) BOOL concealStart;
@property (nonatomic, assign) BOOL concealEnd;
@property (nonatomic, assign) RNSharedElementAnimation animation;
@property (nonatomic, assign) RNSharedElementMoveContent moveContent;
@property (nonatomic, assign) RNSharedElementResize resize;
@property (nonatomic, assign) RNSharedElementAlign align;
@property (nonatomic, strong) RNSharedElementNode* startNode;
@property (nonatomic, strong) RNSharedElementNode* startAncestor;
// The Fabric component view assigns blocks that marshal these engine payloads
// into generated EventEmitter structs.
@property (nonatomic, copy) void (^onMeasureNode)(NSDictionary *body);
@property (nonatomic, copy) void (^onLifecycle)(NSString *phase, NSString *reason);
@property (nonatomic, strong) RNSharedElementNode* endNode;
@property (nonatomic, strong) RNSharedElementNode* endAncestor;

- (instancetype)initWithNodeManager:(RNSharedElementNodeManager*)nodeManager;

// Called from the Fabric component view's layout/finalize callbacks.
- (void)setStartNodeConfigured:(BOOL)startConfigured
             endNodeConfigured:(BOOL)endConfigured;
- (void)setAnimation:(RNSharedElementAnimation)animation
          moveContent:(RNSharedElementMoveContent)moveContent;
- (void)hostBoundsDidChange:(CGRect)bounds;
- (void)hostDidFinalizeProps;

@end

#endif
