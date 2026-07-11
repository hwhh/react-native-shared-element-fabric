import type * as React from "react";
import type { Animated, StyleProp, ViewStyle } from "react-native";

import type { SharedElementMeasureData } from "./internal/measure";
import type {
  SharedElementAlign,
  SharedElementAnimation,
  SharedElementNode,
  SharedElementResize,
} from "./types";

export type SharedElementOnMeasureEvent = Readonly<{
  nativeEvent: SharedElementMeasureData;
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
  animation?: SharedElementAnimation;
  resize?: SharedElementResize;
  align?: SharedElementAlign;
  debug?: boolean;
  style?: StyleProp<ViewStyle>;
  onMeasure?: (event: SharedElementOnMeasureEvent) => void;
  SharedElementComponent?: React.ElementType;
}>;

export type { SharedElementMeasureData } from "./internal/measure";
