import type { HostComponent, ViewProps } from "react-native";
// Same import pattern as RNSharedElementTransitionNativeComponent: RN 0.86
// re-exports codegenNativeComponent from the package root and the codegen
// parser accepts the named root import.
import { codegenNativeComponent } from "react-native";
import type { Float, WithDefault } from "react-native/Libraries/Types/CodegenTypes";

/**
 * Codegen Fabric spec for the RNSharedElementProgressHub native component.
 *
 * One hidden hub per transition session receives the Animated/Reanimated
 * nodePosition (ONE Fabric commit per frame) and fans it out natively to every
 * RNSharedElementTransition view that registered with the same hubId — instead
 * of every plane being its own animated component (one commit per plane per
 * frame).
 *
 *  - hubId         Non-empty string naming the fan-out group. Transition views
 *                  opt in by rendering with the same hubId. Window-scoped
 *                  (registration lives in the per-window registry).
 *  - nodePosition  Float, Animated-driven per frame (0..1).
 *
 * The view renders nothing and must stay out of the way of touch handling.
 *
 * NOTE (iOS): the native descriptor for this component is hand-written inside
 * the pod (RNSharedElementProgressHubComponentView.mm) under distinct C++
 * class names, so the pod compiles against consumers whose codegen artifacts
 * predate this spec. This file remains the source of truth for the JS-side
 * static view config and for Android codegen.
 */
export interface NativeProps extends ViewProps {
  hubId?: WithDefault<string, "">;
  nodePosition?: WithDefault<Float, 0>;
}

export default codegenNativeComponent<NativeProps>(
  "RNSharedElementProgressHub",
) as HostComponent<NativeProps>;
