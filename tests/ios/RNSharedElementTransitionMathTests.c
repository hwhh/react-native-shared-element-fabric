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
  return 0;
}
