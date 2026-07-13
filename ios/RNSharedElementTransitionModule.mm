//
//  RNSharedElementTransitionModule.mm
//  react-native-shared-element
//

#import "RNSharedElementTransitionModule.h"
#import "RNSharedElementNode.h"

#import <RNSharedElementSpec/RNSharedElementSpec.h>

using namespace facebook::react;

@interface RNSharedElementTransitionModule () <NativeRNSharedElementTransitionModuleSpec>
@end

@implementation RNSharedElementTransitionModule

RCT_EXPORT_MODULE(RNSharedElementTransitionModule)

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

// Codegen represents typed object arguments as C++ wrappers on iOS. Treating
// that wrapper as NSDictionary happens to compile (Objective-C selectors do not
// encode parameter types), but ARC then tries to retain a C++ reference and
// aborts at runtime. Keep the generated Fabric signature exact.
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

- (std::shared_ptr<TurboModule>)getTurboModule:(const ObjCTurboModule::InitParams&)params
{
  return std::make_shared<NativeRNSharedElementTransitionModuleSpecJSI>(params);
}

@end
