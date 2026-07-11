import * as React from "react";
import {
  Platform,
  processColor,
  StyleSheet,
} from "react-native";
import type { ImageStyle, StyleProp } from "react-native";

import type {
  SharedElementAlign,
  SharedElementAnimation,
  SharedElementNode,
  SharedElementResize,
} from "../types";

export type PreparedSharedElementNode = Readonly<{
  nodeHandle: number;
  surfaceId: number;
  mountGeneration: number;
  isParent: boolean;
  nodeStyle: string;
}>;

export const nativeAnimationType: Readonly<
  Record<SharedElementAnimation, number>
> = {
  move: 0,
  fade: 1,
  "fade-in": 2,
  "fade-out": 3,
};

export const nativeResizeType: Readonly<Record<SharedElementResize, number>> = {
  auto: 0,
  stretch: 1,
  clip: 2,
  none: 3,
};

export const nativeAlignType: Readonly<Record<SharedElementAlign, number>> = {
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
};

type StyleSourceProps = Readonly<{
  style?: StyleProp<ImageStyle>;
  resizeMode?: ImageStyle["resizeMode"];
}>;

function androidNodeStyle(node: SharedElementNode): Record<string, unknown> {
  const children = node.parentInstance?.props.children;
  const child = React.Children.toArray(children).find(React.isValidElement) as
    | React.ReactElement<StyleSourceProps>
    | undefined;
  const flattened = StyleSheet.flatten(child?.props.style) ?? {};
  const style: Record<string, unknown> = { ...flattened };

  delete style.transform;
  delete style.opacity;
  style.resizeMode = flattened.resizeMode ?? child?.props.resizeMode;

  for (const key of ["backgroundColor", "borderColor", "color"] as const) {
    const value = style[key];
    if (typeof value === "string") {
      style[key] = processColor(value);
    }
  }

  return style;
}

export function prepareNode(
  node: SharedElementNode | null | undefined,
  platform: typeof Platform.OS = Platform.OS
): PreparedSharedElementNode {
  if (!node) {
    return {
      nodeHandle: 0,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: false,
      nodeStyle: "",
    };
  }

  return {
    nodeHandle: node.nodeHandle,
    surfaceId: node.surfaceId ?? 0,
    mountGeneration: node.mountGeneration ?? 0,
    isParent: node.isParent,
    nodeStyle:
      platform === "android" ? JSON.stringify(androidNodeStyle(node)) : "",
  };
}
