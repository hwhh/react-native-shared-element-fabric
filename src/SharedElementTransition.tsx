import * as React from "react";
import { Animated } from "react-native";

import { RNSharedElementTransitionView } from "./RNSharedElementTransitionView";
import { SharedElementTransitionRenderer } from "./internal/SharedElementTransitionRenderer";
import { prepareNode } from "./internal/transitionProps";
import type { SharedElementTransitionProps } from "./SharedElementTransition.types";

export const RNAnimatedSharedElementTransitionView =
  RNSharedElementTransitionView != null
    ? Animated.createAnimatedComponent(RNSharedElementTransitionView)
    : undefined;

/**
 * Compatibility adapter for scalar and React Native Animated progress.
 * Measurement, capture, visibility, clipping, and rendering remain native.
 */
export class SharedElementTransition extends React.PureComponent<SharedElementTransitionProps> {
  static readonly prepareNode = prepareNode;

  render() {
    const {
      position = 0,
      SharedElementComponent = RNAnimatedSharedElementTransitionView,
      ...props
    } = this.props;

    return (
      <SharedElementTransitionRenderer
        {...props}
        SharedElementComponent={SharedElementComponent}
        nativeProgressProps={{ nodePosition: position }}
      />
    );
  }
}

export type {
  SharedElementEndpoint,
  SharedElementMeasureData,
  SharedElementOnLifecycleEvent,
  SharedElementOnMeasureEvent,
  SharedElementProgress,
  SharedElementTransitionProps,
} from "./SharedElementTransition.types";
