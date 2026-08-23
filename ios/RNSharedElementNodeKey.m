#import "RNSharedElementNodeKey.h"

@implementation RNSharedElementNodeKey

- (instancetype)initWithSurfaceId:(int32_t)surfaceId
                          reactTag:(int32_t)reactTag
                   mountGeneration:(int32_t)mountGeneration
                          isParent:(BOOL)isParent
                       captureMode:(RNSharedElementCaptureMode)captureMode
       hierarchyCapturePixelBudget:(int32_t)hierarchyCapturePixelBudget
                 ancestorSurfaceId:(int32_t)ancestorSurfaceId
                       ancestorTag:(int32_t)ancestorTag
                ancestorGeneration:(int32_t)ancestorGeneration
{
  if ((self = [super init])) {
    _surfaceId = surfaceId;
    _reactTag = reactTag;
    _mountGeneration = mountGeneration;
    _isParent = isParent;
    _captureMode = captureMode;
    _hierarchyCapturePixelBudget = MAX(0, hierarchyCapturePixelBudget);
    _ancestorSurfaceId = ancestorSurfaceId;
    _ancestorTag = ancestorTag;
    _ancestorGeneration = ancestorGeneration;
  }
  return self;
}

- (id)copyWithZone:(NSZone *)zone
{
  // The key is immutable and can safely be shared by dictionary owners.
  (void)zone;
  return self;
}

- (BOOL)isEqual:(id)value
{
  if (self == value) return YES;
  if (![value isKindOfClass:[RNSharedElementNodeKey class]]) return NO;
  RNSharedElementNodeKey *other = (RNSharedElementNodeKey *)value;
  return _surfaceId == other.surfaceId &&
    _reactTag == other.reactTag &&
    _mountGeneration == other.mountGeneration &&
    _isParent == other.isParent &&
    _captureMode == other.captureMode &&
    _hierarchyCapturePixelBudget == other.hierarchyCapturePixelBudget &&
    _ancestorSurfaceId == other.ancestorSurfaceId &&
    _ancestorTag == other.ancestorTag &&
    _ancestorGeneration == other.ancestorGeneration;
}

- (NSUInteger)hash
{
  NSUInteger result = (NSUInteger)(uint32_t)_surfaceId;
  result = result * 31u + (NSUInteger)(uint32_t)_reactTag;
  result = result * 31u + (NSUInteger)(uint32_t)_mountGeneration;
  result = result * 31u + (_isParent ? 1u : 0u);
  result = result * 31u + (NSUInteger)_captureMode;
  result = result * 31u + (NSUInteger)(uint32_t)_hierarchyCapturePixelBudget;
  result = result * 31u + (NSUInteger)(uint32_t)_ancestorSurfaceId;
  result = result * 31u + (NSUInteger)(uint32_t)_ancestorTag;
  result = result * 31u + (NSUInteger)(uint32_t)_ancestorGeneration;
  return result;
}

@end
