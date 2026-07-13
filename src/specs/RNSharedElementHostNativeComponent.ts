import type { HostComponent, ViewProps } from "react-native";
import { codegenNativeComponent } from "react-native";
import type {
  DirectEventHandler,
  Int32,
} from "react-native/Libraries/Types/CodegenTypes";

export type SharedElementNodeEvent = Readonly<{
  /** All zeroes explicitly unregister a host detached without a React unmount. */
  nodeHandle: Int32;
  surfaceId: Int32;
  mountGeneration: Int32;
}>;

export interface NativeProps extends ViewProps {
  onSharedElementNode?: DirectEventHandler<SharedElementNodeEvent>;
}

export default codegenNativeComponent<NativeProps>(
  "RNSharedElementHost"
) as HostComponent<NativeProps>;
