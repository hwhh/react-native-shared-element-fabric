import RNSharedElementTransitionNativeComponent from "./specs/RNSharedElementTransitionNativeComponent";
import NativeModule from "./specs/NativeRNSharedElementTransitionModule";

// The codegen component resolves lazily against the Fabric registry, so native
// availability is gated on its companion TurboModule. On web or an unlinked
// build the module is null and the renderer uses its explicit unavailable path.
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
