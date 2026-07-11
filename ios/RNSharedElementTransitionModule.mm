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

// Signature matches the generated NativeRNSharedElementTransitionModuleSpec on
// new arch, and works as a legacy promise method on old arch.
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

#ifdef RCT_NEW_ARCH_ENABLED
- (std::shared_ptr<TurboModule>)getTurboModule:(const ObjCTurboModule::InitParams&)params
{
  return std::make_shared<NativeRNSharedElementTransitionModuleSpecJSI>(params);
}
#endif

@end
