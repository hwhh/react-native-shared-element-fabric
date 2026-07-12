#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class RNSharedElementNodeManager;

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

@end

NS_ASSUME_NONNULL_END
