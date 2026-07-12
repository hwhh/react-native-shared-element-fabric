import type * as React from "react";
import type { Animated, StyleProp, ViewStyle } from "react-native";

import type { SharedElementMeasureData } from "./internal/measure";
import type {
  SharedElementAlign,
  SharedElementAnimation,
  SharedElementNode,
  SharedElementResize,
  SharedElementTransitionLifecycleData,
} from "./types";

export type SharedElementOnMeasureEvent = Readonly<{
  nativeEvent: SharedElementMeasureData;
}>;

export type SharedElementOnLifecycleEvent = Readonly<{
  nativeEvent: SharedElementTransitionLifecycleData;
}>;

export type SharedElementEndpoint = Readonly<{
  node?: SharedElementNode | null;
  ancestor?: SharedElementNode | null;
}>;

export type SharedElementProgress =
  | number
  | Animated.Value
  | Animated.AnimatedInterpolation<number>;

export type SharedElementTransitionProps = Readonly<{
  start?: SharedElementEndpoint;
  end?: SharedElementEndpoint;
  position?: SharedElementProgress;
  /** Stable native session identity used to reject callbacks from superseded transitions. */
  transitionId?: number;
  /** False requests an idempotent native restore while leaving the event emitter mounted. */
  active?: boolean;
  animation?: SharedElementAnimation;
  resize?: SharedElementResize;
  align?: SharedElementAlign;
  debug?: boolean;
  style?: StyleProp<ViewStyle>;
  onMeasure?: (event: SharedElementOnMeasureEvent) => void;
  onLifecycle?: (event: SharedElementOnLifecycleEvent) => void;
  SharedElementComponent?: React.ElementType;
}>;

export type { SharedElementMeasureData } from "./internal/measure";
