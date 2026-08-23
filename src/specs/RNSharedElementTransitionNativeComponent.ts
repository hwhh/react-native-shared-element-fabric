import type { HostComponent, ViewProps } from "react-native";
// RN 0.86 re-exports codegenNativeComponent from the package root, and the RN
// codegen parser accepts the named root import (this is the pattern react-native-
// screens uses). Prefer it over the deep import, which RN 0.86 flags with a
// deprecation warning.
import { codegenNativeComponent } from "react-native";
import type {
  Int32,
  Float,
  Double,
  WithDefault,
  DirectEventHandler,
} from "react-native/Libraries/Types/CodegenTypes";

/**
 * Codegen Fabric spec for the RNSharedElementTransition native component.
 *
 * This is the FROZEN wire contract shared by iOS + Android new arch. The JS
 * wrapper (SharedElementTransition.tsx) marshals the rich public props into the
 * exact shape below before handing them to this component:
 *
 *  - nodePosition          Float, Animated-driven per frame (0..1)
 *  - retainCapture        Bool, opt-in dormant descriptor retention
 *  - refreshRetainedEnd   Bool, opt-in attached END recapture on reactivation
 *  - concealStart         Bool, START endpoint visibility-lease policy
 *  - concealEnd           Bool, END endpoint visibility-lease policy
 *  - moveContent          Int32 enum selecting START/END pixels for MOVE
 *  - animation/resize/align Int32 enum indices (JS maps the string unions)
 *  - startNode/endNode      nested objects; node AND ancestor ALWAYS present.
 *                           Absence is encoded with the sentinel nodeHandle:0
 *                           (real React tags are always > 0).
 *  - nodeStyle              JSON-encoded declarative style fallback. Both
 *                           platforms combine it with the mounted native view;
 *                           codegen cannot type the freeform style bag.
 *  - captureMode            Int32 endpoint capture policy. The default semantic
 *                           path is 0; a fixed-geometry hierarchy backdrop is 1;
 *                           style/chrome without descendant pixels is 2.
 *  - hierarchyCapturePixelBudget Int32 optional hierarchy-only pixel ceiling.
 *                           Zero keeps the native default.
 *  - onMeasureNode          DIRECT event (topMeasureNode); node/contentType are
 *                           plain strings (codegen event payloads don't support
 *                           string-literal unions), cast back in JS. style holds
 *                           the singular representative borderRadius.
 */

type NodeConfig = Readonly<{
  nodeHandle: Int32;
  surfaceId: Int32;
  mountGeneration: Int32;
  isParent: boolean;
  captureMode: Int32;
  hierarchyCapturePixelBudget: Int32;
  nodeStyle: string;
}>;

type NodeSet = Readonly<{
  node: NodeConfig;
  ancestor: NodeConfig;
}>;

// NOTE: RN codegen's EVENT parser cannot dereference named object aliases inside
// a DirectEventHandler payload (it errors "Unable to determine event type for
// 'layout'"). The nested `layout` / `style` objects MUST be inline Readonly<{}>
// literals here. Codegen then auto-names the generated C++ structs after the
// event + property (OnMeasureNodeLayout / OnMeasureNodeStyle), which is exactly
// what RNSharedElementTransitionComponentView.mm reads by field name.
export type MeasureEvent = Readonly<{
  node: string;
  layout: Readonly<{
    x: Double;
    y: Double;
    width: Double;
    height: Double;
    visibleX: Double;
    visibleY: Double;
    visibleWidth: Double;
    visibleHeight: Double;
    contentX: Double;
    contentY: Double;
    contentWidth: Double;
    contentHeight: Double;
  }>;
  contentType: string;
  style: Readonly<{
    borderRadius: Double;
  }>;
}>;

export type LifecycleEvent = Readonly<{
  transitionId: Int32;
  phase: string;
  reason: string;
  startNode: Readonly<{
    nodeHandle: Int32;
    surfaceId: Int32;
    mountGeneration: Int32;
  }>;
  endNode: Readonly<{
    nodeHandle: Int32;
    surfaceId: Int32;
    mountGeneration: Int32;
  }>;
}>;

export interface NativeProps extends ViewProps {
  // Animated-driven per frame (0..1). Optional primitive props carry explicit
  // codegen defaults so both generated platforms share one wire contract.
  nodePosition?: WithDefault<Float, 0>;
  // Single-clock fan-out: when non-empty, this view registers with the
  // same-window RNSharedElementProgressHub carrying the same hubId and takes
  // its per-frame nodePosition from that hub NATIVELY. The nodePosition prop
  // above is then ignored while the hub drives (send it static). Native reads
  // this prop defensively so binaries built against older codegen artifacts
  // simply keep the per-plane path.
  hubId?: WithDefault<string, "">;
  transitionId?: WithDefault<Int32, 0>;
  active?: WithDefault<boolean, true>;
  retainCapture?: WithDefault<boolean, false>;
  refreshRetainedEnd?: WithDefault<boolean, false>;
  concealStart?: WithDefault<boolean, true>;
  concealEnd?: WithDefault<boolean, true>;
  animation?: WithDefault<Int32, 0>;
  moveContent?: WithDefault<Int32, 0>;
  resize?: WithDefault<Int32, 0>;
  align?: WithDefault<Int32, 0>;
  // node AND ancestor are ALWAYS present (sentinel-driven absence), so these
  // object props are required.
  startNode: NodeSet;
  endNode: NodeSet;
  onMeasureNode?: DirectEventHandler<MeasureEvent>;
  onLifecycle?: DirectEventHandler<LifecycleEvent>;
}

export default codegenNativeComponent<NativeProps>(
  "RNSharedElementTransition",
) as HostComponent<NativeProps>;
