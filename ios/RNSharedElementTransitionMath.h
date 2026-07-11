//
//  RNSharedElementTransitionMath.h
//  react-native-shared-element
//

#ifndef RNSharedElementTransitionMath_h
#define RNSharedElementTransitionMath_h

#include <math.h>

static inline double RNSharedElementSanitizeNodePosition(double position)
{
  if (!isfinite(position)) return 0.0;
  if (position <= 0.0) return 0.0;
  if (position >= 1.0) return 1.0;
  return position;
}

#endif
