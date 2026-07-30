import { Platform } from "react-native";
import Animated, {
  useAnimatedProps,
  type SharedValue,
} from "react-native-reanimated";

import { RNSharedElementProgressHubView } from "./RNSharedElementProgressHubView";
import { RNSharedElementTransitionView } from "./RNSharedElementTransitionView";
import { SharedElementTransitionRenderer } from "./internal/SharedElementTransitionRenderer";
import type { SharedElementTransitionProps } from "./SharedElementTransition.types";

const ReanimatedNativeTransition = RNSharedElementTransitionView
  ? Animated.createAnimatedComponent(RNSharedElementTransitionView)
  : undefined;

// The native fan-out hub is implemented on iOS only for now. Android keeps
// per-plane progress (the transition manager accepts and ignores hubId).
const isHubSupported = Platform.OS === "ios";

const ReanimatedProgressHub =
  isHubSupported && RNSharedElementProgressHubView
    ? Animated.createAnimatedComponent(RNSharedElementProgressHubView)
    : undefined;

let hubFallbackWarningShown = false;

function warnHubWithoutProgress() {
  if (hubFallbackWarningShown) return;
  hubFallbackWarningShown = true;
  console.warn(
    "ReanimatedSharedElementTransition: hubId is not supported on this " +
      "platform/build and no `progress` fallback was provided; the " +
      "transition will not animate. Pass `progress` alongside `hubId`.",
  );
}

type BaseProps = Omit<
  SharedElementTransitionProps,
  "position" | "SharedElementComponent"
>;

export type ReanimatedSharedElementTransitionProps = BaseProps &
  Readonly<
    | {
        /** Per-plane progress: this plane is its own animated component. */
        progress: SharedValue<number>;
        hubId?: undefined;
      }
    | {
        /**
         * Single-clock fan-out: take per-frame progress natively from the
         * mounted <SharedElementProgressHub hubId={...}> in the same window.
         * Must be stable for the lifetime of this mounted transition
         * (switching between hub and per-plane progress remounts the native
         * view). iOS-only for now, and it requires a native binary built with
         * hub support — ALSO pass `progress` so Android, older binaries, and
         * web keep the per-plane path as an automatic fallback.
         */
        hubId: string;
        progress?: SharedValue<number>;
      }
  >;

export type SharedElementProgressHubProps = Readonly<{
  /** Fan-out group joined by transitions rendered with the same hubId. */
  hubId: string;
  progress: SharedValue<number>;
}>;

/**
 * One hidden native hub per transition session. Receives the animated
 * nodePosition (a single Fabric commit per frame) and pushes it natively to
 * every ReanimatedSharedElementTransition mounted with the same hubId, so a
 * multi-plane session costs one commit per frame instead of one per plane.
 * Mount it in the same window as (and ideally before/alongside) its planes.
 */
export function SharedElementProgressHub({
  hubId,
  progress,
}: SharedElementProgressHubProps) {
  const animatedProps = useAnimatedProps(() => {
    "worklet";
    const value = progress.value;
    return {
      nodePosition: Number.isFinite(value)
        ? Math.max(0, Math.min(1, value))
        : 0,
    };
  });

  if (!ReanimatedProgressHub) return null;
  return (
    <ReanimatedProgressHub
      hubId={hubId}
      animatedProps={animatedProps}
      pointerEvents="none"
      style={{ position: "absolute", width: 0, height: 0, opacity: 0 }}
    />
  );
}

function PerPlaneProgressTransition({
  progress,
  ...props
}: BaseProps & Readonly<{ progress: SharedValue<number> }>) {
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

// Joins the hub AND keeps forwarding this plane's own animated nodePosition.
// A native binary built with hub support ignores nodePosition while
// hub-joined (see RNSEHubIdAccessor / _hubJoined in
// RNSharedElementTransitionComponentView.mm), so this costs nothing there.
// A native binary built BEFORE hub support landed has no hubId prop at all
// and simply consumes nodePosition as it always did. Dropping this forward
// whenever hubId is set (as a JS-only OTA update can, ahead of the native
// binary it ships against) silently freezes every transition on such a
// binary — this restores the documented automatic fallback.
function HubWithFallbackTransition({
  hubId,
  progress,
  ...props
}: BaseProps & Readonly<{ hubId: string; progress: SharedValue<number> }>) {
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
      SharedElementComponent={RNSharedElementTransitionView}
      nativeProgressProps={{ hubId, animatedProps }}
    />
  );
}

/**
 * Reanimated 4 progress adapter over the same native transition engine.
 * No measurement, capture, or rendering logic is duplicated here.
 *
 * Two progress modes:
 *  - `progress` (default, backward compatible): each plane is its own
 *    animated component receiving nodePosition every frame.
 *  - `hubId`: the plane registers with the SharedElementProgressHub of the
 *    same id and receives progress natively — no per-plane animatedProps and
 *    no per-plane Fabric commits.
 */
export function ReanimatedSharedElementTransition(
  props: ReanimatedSharedElementTransitionProps,
) {
  const { hubId, progress, ...rest } = props;
  if (hubId != null && isHubSupported) {
    if (progress != null) {
      return (
        <HubWithFallbackTransition {...rest} hubId={hubId} progress={progress} />
      );
    }
    return (
      <SharedElementTransitionRenderer
        {...rest}
        SharedElementComponent={RNSharedElementTransitionView}
        nativeProgressProps={{ hubId }}
      />
    );
  }
  if (progress != null) {
    return <PerPlaneProgressTransition {...rest} progress={progress} />;
  }
  // hubId on an unsupported platform without a progress fallback: render the
  // session statically so endpoints/lifecycle still work, and say why.
  warnHubWithoutProgress();
  return (
    <SharedElementTransitionRenderer
      {...rest}
      SharedElementComponent={RNSharedElementTransitionView}
      nativeProgressProps={{ nodePosition: 0 }}
    />
  );
}
