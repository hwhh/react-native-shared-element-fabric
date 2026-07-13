import Animated, {
  useAnimatedProps,
  type SharedValue,
} from "react-native-reanimated";

import { RNSharedElementTransitionView } from "./RNSharedElementTransitionView";
import { SharedElementTransitionRenderer } from "./internal/SharedElementTransitionRenderer";
import type { SharedElementTransitionProps } from "./SharedElementTransition.types";

const ReanimatedNativeTransition = RNSharedElementTransitionView
  ? Animated.createAnimatedComponent(RNSharedElementTransitionView)
  : undefined;

export type ReanimatedSharedElementTransitionProps = Omit<
  SharedElementTransitionProps,
  "position" | "SharedElementComponent"
> &
  Readonly<{
    progress: SharedValue<number>;
  }>;

/**
 * Reanimated 4 progress adapter over the same native transition engine.
 * No measurement, capture, or rendering logic is duplicated here.
 */
export function ReanimatedSharedElementTransition({
  progress,
  ...props
}: ReanimatedSharedElementTransitionProps) {
  const animatedProps = useAnimatedProps(() => {
    "worklet";
    const value = progress.value;
    return {
      nodePosition: Number.isFinite(value)
        ? Math.max(0, Math.min(1, value))
        : 0,
    };
  });

  return (
    <SharedElementTransitionRenderer
      {...props}
      SharedElementComponent={ReanimatedNativeTransition}
      nativeProgressProps={{ animatedProps }}
    />
  );
}
