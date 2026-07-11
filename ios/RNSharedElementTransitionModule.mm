//
//  RNSharedElementTransitionModule.mm
//  react-native-shared-element
//

#import "RNSharedElementTransitionModule.h"
#import "RNSharedElementNode.h"

#import <React/RCTBridge.h>
#import <React/RCTSurfacePresenterStub.h>

#ifdef RCT_NEW_ARCH_ENABLED
#import <RNSharedElementSpec/RNSharedElementSpec.h>
#endif

#ifdef RCT_NEW_ARCH_ENABLED
using namespace facebook::react;

@interface RNSharedElementTransitionModule () <NativeRNSharedElementTransitionModuleSpec>
@end
#endif

@implementation RNSharedElementTransitionModule

RCT_EXPORT_MODULE(RNSharedElementTransitionModule)

@synthesize bridge = _bridge;

// Weak: the bridge/proxy and its surface presenter are owned by RCTHost for the
// app lifetime; we only borrow references and must not create a retain cycle.
static __weak id<RCTSurfacePresenterStub> _rnseSharedSurfacePresenter = nil;
static __weak RCTBridge* _rnseSharedBridge = nil;

// LAZY on purpose. Under bridgeless RN, -setBridge: fires very early — before the
// RCTBridgeProxy's surfacePresenter has been wired by RCTHost — so capturing the
// presenter eagerly there yields nil forever. Re-fetch from the retained bridge
// each time we still don't have one; by the first transition it is populated.
+ (id)sharedSurfacePresenter
{
  if (_rnseSharedSurfacePresenter == nil &&
      [_rnseSharedBridge respondsToSelector:@selector(surfacePresenter)]) {
    _rnseSharedSurfacePresenter = (id<RCTSurfacePresenterStub>)[_rnseSharedBridge surfacePresenter];
  }
  return _rnseSharedSurfacePresenter;
}

- (void)setBridge:(RCTBridge*)bridge
{
  _bridge = bridge;
  _rnseSharedBridge = bridge;
  // May be nil this early under bridgeless; +sharedSurfacePresenter re-fetches lazily.
  if ([bridge respondsToSelector:@selector(surfacePresenter)]) {
    _rnseSharedSurfacePresenter = (id<RCTSurfacePresenterStub>)[bridge surfacePresenter];
  }
}

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

// Codegen represents typed object arguments as C++ wrappers on iOS. Treating
// that wrapper as NSDictionary happens to compile (Objective-C selectors do not
// encode parameter types), but ARC then tries to retain a C++ reference and
// aborts at runtime. Keep the generated signature exact on Fabric and retain a
// dictionary implementation for legacy-architecture consumers.
#ifdef RCT_NEW_ARCH_ENABLED
RCT_EXPORT_METHOD(configure:(JS::NativeRNSharedElementTransitionModule::RNSharedElementConfigureOptions&)config
                  resolve:(RCTPromiseResolveBlock)resolve
                  reject:(RCTPromiseRejectBlock)reject)
{
  NSMutableArray<NSArray<NSString*>*>* imageResolvers = [NSMutableArray array];
  for (auto imageResolver : config.imageResolvers()) {
    NSMutableArray<NSString*>* path = [NSMutableArray array];
    for (NSString* name : imageResolver) {
      if (name != nil) {
        [path addObject:name];
      }
    }
    [imageResolvers addObject:[path copy]];
  }
  [RNSharedElementNode setImageResolvers:[imageResolvers copy]];
  resolve(@(YES));
}
#else
RCT_EXPORT_METHOD(configure:(NSDictionary*)config
                  resolve:(RCTPromiseResolveBlock)resolve
                  reject:(RCTPromiseRejectBlock)reject)
{
  NSArray* imageResolvers = [config valueForKey:@"imageResolvers"];
  if (imageResolvers != nil) {
    [RNSharedElementNode setImageResolvers:imageResolvers];
  }
  resolve(@(YES));
}
#endif

#ifdef RCT_NEW_ARCH_ENABLED
- (std::shared_ptr<TurboModule>)getTurboModule:(const ObjCTurboModule::InitParams&)params
{
  return std::make_shared<NativeRNSharedElementTransitionModuleSpecJSI>(params);
}
#endif

@end
