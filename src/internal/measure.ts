import type { MeasureEvent } from "../specs/RNSharedElementTransitionNativeComponent";
import type {
  SharedElementContentType,
  SharedElementNodeType,
} from "../types";

export type SharedElementMeasureData = Readonly<{
  node: SharedElementNodeType;
  layout: Readonly<{
    x: number;
    y: number;
    width: number;
    height: number;
    visibleX: number;
    visibleY: number;
    visibleWidth: number;
    visibleHeight: number;
    contentX: number;
    contentY: number;
    contentWidth: number;
    contentHeight: number;
  }>;
  contentType: SharedElementContentType;
  style: Readonly<{
    borderRadius: number;
  }>;
}>;

const nodeTypes = new Set<SharedElementNodeType>([
  "startNode",
  "endNode",
  "startAncestor",
  "endAncestor",
]);

const contentTypes: Readonly<Record<string, SharedElementContentType>> = {
  none: "none",
  image: "image",
  snapshotImage: "snapshotImage",
  snapshotView: "snapshotView",
  // Android's current renderer names the same canonical capture kinds by its
  // draw adapter. Normalize them at the public boundary.
  generic: "snapshotImage",
  view: "snapshotView",
};

export function parseMeasureEvent(
  event: MeasureEvent
): SharedElementMeasureData | null {
  if (!nodeTypes.has(event.node as SharedElementNodeType)) return null;
  const contentType = contentTypes[event.contentType];
  if (!contentType) return null;

  const values = [
    event.layout.x,
    event.layout.y,
    event.layout.width,
    event.layout.height,
    event.layout.visibleX,
    event.layout.visibleY,
    event.layout.visibleWidth,
    event.layout.visibleHeight,
    event.layout.contentX,
    event.layout.contentY,
    event.layout.contentWidth,
    event.layout.contentHeight,
    event.style.borderRadius,
  ];
  if (!values.every(Number.isFinite)) return null;

  return {
    node: event.node as SharedElementNodeType,
    layout: event.layout,
    contentType,
    style: event.style,
  };
}
