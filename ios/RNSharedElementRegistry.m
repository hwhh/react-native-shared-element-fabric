#import "RNSharedElementRegistry.h"

#import <objc/runtime.h>
#import <React/RCTComponent.h>

@interface RNSharedElementRegistryEntry : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, assign) int32_t generation;
@end

@implementation RNSharedElementRegistryEntry
@end

@implementation RNSharedElementRegistry {
  NSMutableDictionary<NSString *, RNSharedElementRegistryEntry *> *_entries;
  int32_t _nextGeneration;
}

static void *RNSharedElementRegistryAssociationKey = &RNSharedElementRegistryAssociationKey;

+ (nullable instancetype)registryForView:(UIView *)view create:(BOOL)create
{
  UIWindow *window = view.window;
  if (window == nil) return nil;

  RNSharedElementRegistry *registry = objc_getAssociatedObject(window, RNSharedElementRegistryAssociationKey);
  if (registry == nil && create) {
    registry = [[RNSharedElementRegistry alloc] init];
    objc_setAssociatedObject(
      window,
      RNSharedElementRegistryAssociationKey,
      registry,
      OBJC_ASSOCIATION_RETAIN_NONATOMIC
    );
  }
  return registry;
}

+ (int32_t)surfaceIdForView:(UIView *)view
{
  UIView *current = view;
  while (current != nil) {
    if (RCTIsReactRootView(@(current.tag))) return (int32_t)current.tag;
    current = current.superview;
  }
  return 0;
}

- (instancetype)init
{
  if ((self = [super init])) {
    _entries = [NSMutableDictionary new];
    _nextGeneration = 0;
  }
  return self;
}

- (NSString *)keyForSurfaceId:(int32_t)surfaceId tag:(int32_t)tag
{
  return [NSString stringWithFormat:@"%d:%d", surfaceId, tag];
}

- (int32_t)nextGeneration
{
  _nextGeneration = _nextGeneration == INT32_MAX ? 1 : _nextGeneration + 1;
  return _nextGeneration;
}

- (int32_t)registerView:(UIView *)view surfaceId:(int32_t)surfaceId tag:(int32_t)tag
{
  NSAssert([NSThread isMainThread], @"Shared-element hosts register on the main thread");
  int32_t generation = [self nextGeneration];
  RNSharedElementRegistryEntry *entry = [RNSharedElementRegistryEntry new];
  entry.view = view;
  entry.generation = generation;
  _entries[[self keyForSurfaceId:surfaceId tag:tag]] = entry;
  return generation;
}

- (void)unregisterView:(UIView *)view
              surfaceId:(int32_t)surfaceId
                    tag:(int32_t)tag
             generation:(int32_t)generation
{
  NSAssert([NSThread isMainThread], @"Shared-element hosts unregister on the main thread");
  NSString *key = [self keyForSurfaceId:surfaceId tag:tag];
  RNSharedElementRegistryEntry *entry = _entries[key];
  if (entry.view == view && entry.generation == generation) {
    [_entries removeObjectForKey:key];
  }
}

- (nullable UIView *)resolveSurfaceId:(int32_t)surfaceId
                                  tag:(int32_t)tag
                           generation:(int32_t)generation
{
  NSAssert([NSThread isMainThread], @"Shared-element hosts resolve on the main thread");
  RNSharedElementRegistryEntry *entry = _entries[[self keyForSurfaceId:surfaceId tag:tag]];
  if (entry == nil || entry.generation != generation || entry.view.window == nil) {
    return nil;
  }
  return entry.view;
}

@end
