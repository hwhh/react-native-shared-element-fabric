#import <Foundation/Foundation.h>

#include <assert.h>

#import "../../ios/RNSharedElementNodeKey.h"

static RNSharedElementNodeKey *RNSEKey(
  int32_t surfaceId,
  int32_t reactTag,
  int32_t mountGeneration,
  BOOL isParent,
  RNSharedElementCaptureMode captureMode,
  int32_t hierarchyCapturePixelBudget,
  int32_t ancestorSurfaceId,
  int32_t ancestorTag,
  int32_t ancestorGeneration)
{
  return [[RNSharedElementNodeKey alloc]
    initWithSurfaceId:surfaceId
    reactTag:reactTag
    mountGeneration:mountGeneration
    isParent:isParent
    captureMode:captureMode
    hierarchyCapturePixelBudget:hierarchyCapturePixelBudget
    ancestorSurfaceId:ancestorSurfaceId
    ancestorTag:ancestorTag
    ancestorGeneration:ancestorGeneration];
}

static void RNSEAssertDifferent(
  RNSharedElementNodeKey *left,
  RNSharedElementNodeKey *right)
{
  assert(![left isEqual:right]);
  assert(![right isEqual:left]);
}

int main(void)
{
  @autoreleasepool {
    RNSharedElementNodeKey *base = RNSEKey(
      11, 42, 7, NO, RNSharedElementCaptureModeDefault, 0, 11, 9, 3
    );
    RNSharedElementNodeKey *equal = RNSEKey(
      11, 42, 7, NO, RNSharedElementCaptureModeDefault, 0, 11, 9, 3
    );

    assert(base != equal);
    assert([base isEqual:equal]);
    assert(base.hash == equal.hash);
    assert([base copy] == base);

    NSDictionary<RNSharedElementNodeKey *, NSString *> *items = @{base: @"endpoint"};
    assert([items[equal] isEqualToString:@"endpoint"]);

    RNSEAssertDifferent(
      base,
      RNSEKey(12, 42, 7, NO, RNSharedElementCaptureModeDefault, 0, 11, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 43, 7, NO, RNSharedElementCaptureModeDefault, 0, 11, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 8, NO, RNSharedElementCaptureModeDefault, 0, 11, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 7, YES, RNSharedElementCaptureModeDefault, 0, 11, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 7, NO, RNSharedElementCaptureModeHierarchy, 0, 11, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 7, NO, RNSharedElementCaptureModeChrome, 0, 11, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 7, NO, RNSharedElementCaptureModeDefault, 0, 12, 9, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 7, NO, RNSharedElementCaptureModeDefault, 0, 11, 10, 3)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(11, 42, 7, NO, RNSharedElementCaptureModeDefault, 0, 11, 9, 4)
    );
    RNSEAssertDifferent(
      base,
      RNSEKey(
        11, 42, 7, NO, RNSharedElementCaptureModeDefault, 2000000, 11, 9, 3
      )
    );
  }
  return 0;
}
