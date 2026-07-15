import * as React from "react";
import { DynamicColorIOS, PlatformColor } from "react-native";

import {
  nativeAlignType,
  nativeAnimationType,
  nativeMoveContentType,
  nativeResizeType,
  prepareNode,
} from "../src/internal/transitionProps";
import type { SharedElementNode } from "../src/types";

describe("native transition prop contract", () => {
  function nodeWithChildren(children: React.ReactNode): SharedElementNode {
    return {
      ref: null,
      nodeHandle: 42,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: true,
      parentInstance: { props: { children } },
    };
  }

  it("keeps the upstream enum ordinals stable", () => {
    expect(nativeAnimationType).toEqual({
      move: 0,
      fade: 1,
      "fade-in": 2,
      "fade-out": 3,
    });
    expect(nativeMoveContentType).toEqual({
      start: 0,
      end: 1,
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

  it("serializes one platform-neutral style fallback with endpoint identity", () => {
    const child = React.createElement("View", {
      style: {
        backgroundColor: "#123456",
        borderBottomRightRadius: 17,
        opacity: 0.4,
        transform: [{ scale: 2 }],
      },
    });
    const node = nodeWithChildren(child);

    const prepared = prepareNode(node, "ios");
    expect(prepared).toMatchObject({
      nodeHandle: 42,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: true,
    });
    expect(JSON.parse(prepared.nodeStyle)).toEqual({
      backgroundColor: expect.any(Number),
      borderBottomRightRadius: 17,
    });
    expect(prepareNode(node, "android").nodeStyle).toBe(prepared.nodeStyle);
  });

  it("serializes only the supported finite style schema", () => {
    const child = React.createElement("View", {
      resizeMode: "cover",
      style: {
        backgroundColor: "#123456",
        borderColor: "#abcdef",
        shadowColor: "black",
        borderWidth: 2,
        borderRadius: "50%",
        borderTopLeftRadius: 12,
        elevation: Number.POSITIVE_INFINITY,
        shadowOpacity: 0.25,
        shadowRadius: Number.NaN,
        shadowOffset: { width: 3, height: 4 },
        borderStyle: "dashed",
        color: "red",
        opacity: 0.4,
        tintColor: "blue",
        transform: [{ scale: 2 }],
        width: 100,
      },
    });

    expect(
      JSON.parse(prepareNode(nodeWithChildren(child), "ios").nodeStyle),
    ).toEqual({
      backgroundColor: expect.any(Number),
      borderColor: expect.any(Number),
      shadowColor: expect.any(Number),
      borderWidth: 2,
      borderTopLeftRadius: 12,
      shadowOpacity: 0.25,
      shadowOffset: { width: 3, height: 4 },
      borderStyle: "dashed",
      resizeMode: "cover",
    });
  });

  it("retains JSON-safe platform and dynamic color objects", () => {
    const child = React.createElement("View", {
      style: {
        backgroundColor: PlatformColor("systemBlueColor"),
        shadowColor: DynamicColorIOS({ light: "white", dark: "black" }),
      },
    });

    const style = JSON.parse(
      prepareNode(nodeWithChildren(child), "ios").nodeStyle,
    );
    expect(style.backgroundColor).toEqual({
      semantic: ["systemBlueColor"],
    });
    expect(style.shadowColor).toEqual({
      dynamic: {
        light: expect.any(Number),
        dark: expect.any(Number),
      },
    });
  });

  it("does not guess a style source when there is not exactly one element", () => {
    const first = React.createElement("View", {
      key: "first",
      style: { backgroundColor: "red" },
    });
    const second = React.createElement("View", {
      key: "second",
      style: { backgroundColor: "blue" },
    });

    expect(
      JSON.parse(prepareNode(nodeWithChildren(null), "ios").nodeStyle),
    ).toEqual({});
    expect(
      JSON.parse(
        prepareNode(nodeWithChildren([first, second]), "ios").nodeStyle,
      ),
    ).toEqual({});
  });

  it("drops unsupported enum and incomplete offset values", () => {
    const child = React.createElement("View", {
      resizeMode: "invalid",
      style: {
        borderStyle: "double",
        resizeMode: "invalid",
        shadowOffset: { width: 3, height: Number.NaN },
      },
    });

    expect(
      JSON.parse(prepareNode(nodeWithChildren(child), "android").nodeStyle),
    ).toEqual({});
  });
});
