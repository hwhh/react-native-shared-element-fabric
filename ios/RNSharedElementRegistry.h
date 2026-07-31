#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class RNSharedElementNodeManager;
@class RNSharedElementTransition;

/** Window-scoped registry for Fabric endpoint hosts. */
@interface RNSharedElementRegistry : NSObject

@property (nonatomic, readonly) RNSharedElementNodeManager *nodeManager;

+ (nullable instancetype)registryForView:(UIView *)view create:(BOOL)create;

- (int32_t)registerView:(UIView *)view
              surfaceId:(int32_t)surfaceId
                    tag:(int32_t)tag;
- (void)unregisterView:(UIView *)view
              surfaceId:(int32_t)surfaceId
                    tag:(int32_t)tag
             generation:(int32_t)generation;
- (nullable UIView *)resolveSurfaceId:(int32_t)surfaceId
                                  tag:(int32_t)tag
                           generation:(int32_t)generation;

// Single-clock progress fan-out. Transition engines register (weakly) under a
// hubId; the hub component publishes one nodePosition per frame which is
// written directly into every registered engine. Registration immediately
// applies the hub's last published position so late-mounting planes join the
// clock mid-flight instead of freezing at their initial position.
- (void)registerTransition:(RNSharedElementTransition *)transition
                  forHubId:(NSString *)hubId;
- (void)unregisterTransition:(RNSharedElementTransition *)transition
                    forHubId:(NSString *)hubId;
- (void)publishHubNodePosition:(CGFloat)nodePosition forHubId:(NSString *)hubId;
/** Drops the retained last position (hub unmount / id change). */
- (void)clearHubStateForHubId:(NSString *)hubId;

@end

NS_ASSUME_NONNULL_END
