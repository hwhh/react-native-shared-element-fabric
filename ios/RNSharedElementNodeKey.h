#import <Foundation/Foundation.h>
#import "RNSharedElementTypes.h"

NS_ASSUME_NONNULL_BEGIN

/** Immutable identity for one endpoint and its normalization ancestor. */
@interface RNSharedElementNodeKey : NSObject <NSCopying>

@property (nonatomic, readonly) int32_t surfaceId;
@property (nonatomic, readonly) int32_t reactTag;
@property (nonatomic, readonly) int32_t mountGeneration;
@property (nonatomic, readonly) BOOL isParent;
@property (nonatomic, readonly) RNSharedElementCaptureMode captureMode;
@property (nonatomic, readonly) int32_t hierarchyCapturePixelBudget;
@property (nonatomic, readonly) int32_t ancestorSurfaceId;
@property (nonatomic, readonly) int32_t ancestorTag;
@property (nonatomic, readonly) int32_t ancestorGeneration;

- (instancetype)initWithSurfaceId:(int32_t)surfaceId
                          reactTag:(int32_t)reactTag
                   mountGeneration:(int32_t)mountGeneration
                          isParent:(BOOL)isParent
                       captureMode:(RNSharedElementCaptureMode)captureMode
       hierarchyCapturePixelBudget:(int32_t)hierarchyCapturePixelBudget
                 ancestorSurfaceId:(int32_t)ancestorSurfaceId
                       ancestorTag:(int32_t)ancestorTag
                ancestorGeneration:(int32_t)ancestorGeneration NS_DESIGNATED_INITIALIZER;

- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
