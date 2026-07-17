#include <assert.h>
#include <math.h>

#include "../../ios/RNSharedElementTransitionMath.h"

int main(void)
{
  assert(RNSharedElementSanitizeNodePosition(-10.0) == 0.0);
  assert(RNSharedElementSanitizeNodePosition(-0.0) == 0.0);
  assert(RNSharedElementSanitizeNodePosition(0.0) == 0.0);
  assert(RNSharedElementSanitizeNodePosition(0.25) == 0.25);
  assert(RNSharedElementSanitizeNodePosition(1.0) == 1.0);
  assert(RNSharedElementSanitizeNodePosition(10.0) == 1.0);
  assert(RNSharedElementSanitizeNodePosition(NAN) == 0.0);
  assert(RNSharedElementSanitizeNodePosition(INFINITY) == 0.0);
  assert(RNSharedElementSanitizeNodePosition(-INFINITY) == 0.0);

  // MOVE captures exactly one pixel owner. The preferred endpoint wins when
  // present; otherwise the sole configured endpoint remains compatible.
  assert(RNSharedElementEndpointRequiresContent(true, false, true, true, false));
  assert(!RNSharedElementEndpointRequiresContent(true, false, true, true, true));
  assert(!RNSharedElementEndpointRequiresContent(true, true, true, true, false));
  assert(RNSharedElementEndpointRequiresContent(true, true, true, true, true));
  assert(RNSharedElementEndpointRequiresContent(true, true, true, false, false));
  assert(!RNSharedElementEndpointRequiresContent(true, true, true, false, true));
  assert(!RNSharedElementEndpointRequiresContent(true, false, false, true, false));
  assert(RNSharedElementEndpointRequiresContent(true, false, false, true, true));
  assert(!RNSharedElementEndpointRequiresContent(true, false, false, false, false));
  assert(!RNSharedElementEndpointRequiresContent(true, false, false, false, true));

  // FADE, FADE_IN, and FADE_OUT all keep full endpoint captures. The helper
  // receives `animationIsMove = false` for each of those modes.
  assert(RNSharedElementEndpointRequiresContent(false, false, true, true, false));
  assert(RNSharedElementEndpointRequiresContent(false, false, true, true, true));
  assert(RNSharedElementEndpointRequiresContent(false, true, true, false, false));
  assert(!RNSharedElementEndpointRequiresContent(false, true, true, false, true));
  assert(!RNSharedElementEndpointRequiresContent(false, false, false, true, false));
  assert(RNSharedElementEndpointRequiresContent(false, false, false, true, true));
  return 0;
}
