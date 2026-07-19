//
//  RNSharedElementTransitionMath.h
//  react-native-shared-element
//

#ifndef RNSharedElementTransitionMath_h
#define RNSharedElementTransitionMath_h

#include <stdbool.h>
#include <math.h>

static inline double RNSharedElementSanitizeNodePosition(double position)
{
  if (!isfinite(position)) return 0.0;
  if (position <= 0.0) return 0.0;
  if (position >= 1.0) return 1.0;
  return position;
}

/**
 * Returns whether one endpoint must own immutable pixels for the current
 * animation. MOVE has exactly one content owner; its preferred endpoint wins
 * when configured and otherwise falls back to the sole available endpoint.
 * Every non-MOVE animation keeps the upstream full-endpoint capture contract.
 */
static inline bool RNSharedElementEndpointRequiresContent(
  bool animationIsMove,
  bool movePrefersEnd,
  bool startConfigured,
  bool endConfigured,
  bool endpointIsEnd)
{
  if (!animationIsMove) return endpointIsEnd ? endConfigured : startConfigured;

  bool moveUsesEnd =
    (movePrefersEnd && endConfigured) || (!startConfigured && endConfigured);
  return endpointIsEnd
    ? moveUsesEnd
    : (startConfigured && !moveUsesEnd);
}

#endif
