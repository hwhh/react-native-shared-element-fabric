import type * as React from "react";

export type SharedElementCaptureMode = "default" | "hierarchy" | "chrome";

export type SharedElementParentInstance = Readonly<{
  props: Readonly<{
    children?: React.ReactNode;
  }>;
}>;

export type SharedElementNode = {
  ref: unknown;
  nodeHandle: number;
  /** Fabric surface identity. Zero denotes the nodeFromRef compatibility path. */
  surfaceId?: number;
  /** Native host mount identity. Zero denotes the nodeFromRef compatibility path. */
  mountGeneration?: number;
  isParent: boolean;
  /** Native endpoint capture policy. Defaults to semantic node capture. */
  captureMode?: SharedElementCaptureMode;
  /** Pixel ceiling for hierarchy capture. Zero or absent keeps the default. */
  hierarchyCapturePixelBudget?: number;
  /** @deprecated Internal compatibility data; native endpoint hosts supersede it. */
  parentInstance?: SharedElementParentInstance;
};

export type SharedElementAnimation = "move" | "fade" | "fade-in" | "fade-out";

/** Immutable endpoint pixels rendered by `animation="move"`. */
export type SharedElementMoveContent = "start" | "end";

export type SharedElementResize = "auto" | "stretch" | "clip" | "none";

export type SharedElementAlign =
  | "auto"
  | "left-top"
  | "left-center"
  | "left-bottom"
  | "right-top"
  | "right-center"
  | "right-bottom"
  | "center-top"
  | "center-center"
  | "center-bottom";

export type SharedElementNodeType =
  "startNode" | "endNode" | "startAncestor" | "endAncestor";

export type SharedElementContentType =
  "none" | "snapshotView" | "snapshotImage" | "image";

export type SharedElementTransitionPhase =
  "start-ready" | "end-ready" | "ready" | "restored" | "capture-failed";

export type SharedElementIdentity = Readonly<{
  nodeHandle: number;
  surfaceId: number;
  mountGeneration: number;
}>;

export type SharedElementTransitionLifecycleData = Readonly<{
  transitionId: number;
  phase: SharedElementTransitionPhase;
  reason: string;
  startNode: SharedElementIdentity;
  endNode: SharedElementIdentity;
}>;
