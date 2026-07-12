#import "RNSharedElementRegistry.h"

#import <objc/runtime.h>

#import "RNSharedElementNodeManager.h"

@interface RNSharedElementRegistryEntry : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, assign) int32_t generation;
@end

@implementation RNSharedElementRegistryEntry
@end

@implementation RNSharedElementRegistry {
  NSMutableDictionary<NSString *, RNSharedElementRegistryEntry *> *_entries;
  int32_t _nextGeneration;
  RNSharedElementNodeManager *_nodeManager;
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

- (instancetype)init
{
  if ((self = [super init])) {
    _entries = [NSMutableDictionary new];
    _nextGeneration = 0;
    _nodeManager = [[RNSharedElementNodeManager alloc] init];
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
  NSString *key = [self keyForSurfaceId:surfaceId tag:tag];
  RNSharedElementRegistryEntry *entry = _entries[key];
  UIView *view = entry.view;
  if (entry != nil && view == nil) {
    [_entries removeObjectForKey:key];
  }
  if (entry == nil || entry.generation != generation || view.window == nil) {
    return nil;
  }
  return view;
}

@end
