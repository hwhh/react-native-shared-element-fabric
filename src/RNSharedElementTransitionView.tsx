import RNSharedElementTransitionNativeComponent from "./specs/RNSharedElementTransitionNativeComponent";
import NativeModule from "./specs/NativeRNSharedElementTransitionModule";

// Under the new architecture the codegen component is always defined at import
// time (it resolves lazily against the Fabric registry), so availability is
// gated on the companion TurboModule instead. On old arch this same module is
// reached via legacy-module interop; on web / unlinked builds it is null and
// the SharedElementComponent-undefined fallback path takes over.
const isAvailable = !!NativeModule;

if (NativeModule) {
  NativeModule.configure({
    imageResolvers: [
      "RNPhotoView.MWTapDetectingImageView", // react-native-photo-view
    ].map((path) => path.split(".")),
  });
}

export const RNSharedElementTransitionView = isAvailable
  ? RNSharedElementTransitionNativeComponent
  : undefined;
