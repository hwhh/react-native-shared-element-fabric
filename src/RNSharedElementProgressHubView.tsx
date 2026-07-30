import RNSharedElementProgressHubNativeComponent from "./specs/RNSharedElementProgressHubNativeComponent";
import NativeModule from "./specs/NativeRNSharedElementTransitionModule";

// Availability is gated on the companion TurboModule, exactly like the
// transition view: on web or an unlinked build the module is null and callers
// fall back to per-plane progress (or render nothing).
export const RNSharedElementProgressHubView = NativeModule
  ? RNSharedElementProgressHubNativeComponent
  : undefined;
