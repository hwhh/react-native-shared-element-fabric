import {
  nativeAlignType,
  nativeAnimationType,
  nativeResizeType,
  prepareNode,
} from "../src/internal/transitionProps";
import type { SharedElementNode } from "../src/types";

describe("native transition prop contract", () => {
  it("keeps the upstream enum ordinals stable", () => {
    expect(nativeAnimationType).toEqual({
      move: 0,
      fade: 1,
      "fade-in": 2,
      "fade-out": 3,
    });
    expect(nativeResizeType).toEqual({
      auto: 0,
      stretch: 1,
      clip: 2,
      none: 3,
    });
    expect(nativeAlignType).toEqual({
      auto: 0,
      "left-top": 1,
      "left-center": 2,
      "left-bottom": 3,
      "right-top": 4,
      "right-center": 5,
      "right-bottom": 6,
      "center-top": 7,
      "center-center": 8,
      "center-bottom": 9,
    });
  });

  it("uses a total sentinel object for an absent endpoint", () => {
    expect(prepareNode(null, "ios")).toEqual({
      nodeHandle: 0,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: false,
      nodeStyle: "",
    });
  });

  it("preserves endpoint identity without serializing JS style on iOS", () => {
    const node: SharedElementNode = {
      ref: null,
      nodeHandle: 42,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: true,
    };

    expect(prepareNode(node, "ios")).toEqual({
      nodeHandle: 42,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: true,
      nodeStyle: "",
    });
  });
});
