import * as React from "react";
import { Platform, processColor, StyleSheet } from "react-native";
import type { ColorValue, ImageStyle, StyleProp } from "react-native";

import type {
  SharedElementAlign,
  SharedElementAnimation,
  SharedElementCaptureMode,
  SharedElementMoveContent,
  SharedElementNode,
  SharedElementResize,
} from "../types";
import { normalizeHierarchyCapturePixelBudget } from "./capturePixelBudget";

export type PreparedSharedElementNode = Readonly<{
  nodeHandle: number;
  surfaceId: number;
  mountGeneration: number;
  isParent: boolean;
  captureMode: number;
  hierarchyCapturePixelBudget: number;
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

export const nativeMoveContentType: Readonly<
  Record<SharedElementMoveContent, number>
> = {
  start: 0,
  end: 1,
};

export const nativeCaptureMode: Readonly<
  Record<SharedElementCaptureMode, number>
> = {
  default: 0,
  hierarchy: 1,
  chrome: 2,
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

const COLOR_KEYS = ["backgroundColor", "borderColor", "shadowColor"] as const;

const NUMERIC_KEYS = [
  "borderWidth",
  "borderRadius",
  "borderTopStartRadius",
  "borderTopEndRadius",
  "borderBottomStartRadius",
  "borderBottomEndRadius",
  "borderTopLeftRadius",
  "borderTopRightRadius",
  "borderBottomLeftRadius",
  "borderBottomRightRadius",
  "elevation",
  "shadowOpacity",
  "shadowRadius",
] as const;

const BORDER_STYLES = new Set(["solid", "dotted", "dashed"]);
const RESIZE_MODES = new Set([
  "cover",
  "contain",
  "stretch",
  "repeat",
  "center",
]);

function serializedColor(value: unknown): unknown {
  try {
    const color = processColor(value as ColorValue);
    if (typeof color === "number") {
      return Number.isFinite(color) ? color : undefined;
    }
    if (color == null || typeof color !== "object") {
      return undefined;
    }

    // Platform and wide-gamut colors are native-value objects. Round-tripping
    // guarantees the fallback can cross the JSON bridge without losing them.
    const json = JSON.stringify(color);
    if (json == null) {
      return undefined;
    }
    const parsed: unknown = JSON.parse(json);
    return parsed != null && typeof parsed === "object" ? parsed : undefined;
  } catch {
    return undefined;
  }
}

function nativeNodeStyle(node: SharedElementNode): Record<string, unknown> {
  const style: Record<string, unknown> = {};
  const children = React.Children.toArray(
    node.parentInstance?.props.children,
  ).filter(React.isValidElement);
  if (children.length !== 1) {
    return style;
  }

  const child = children[0] as React.ReactElement<StyleSourceProps>;
  const flattened = StyleSheet.flatten(child?.props.style) ?? {};
  const source = flattened as Record<string, unknown>;

  for (const key of COLOR_KEYS) {
    const color = serializedColor(source[key]);
    if (color !== undefined) {
      style[key] = color;
    }
  }

  for (const key of NUMERIC_KEYS) {
    const value = source[key];
    if (typeof value === "number" && Number.isFinite(value)) {
      style[key] = value;
    }
  }

  const borderStyle = source.borderStyle;
  if (typeof borderStyle === "string" && BORDER_STYLES.has(borderStyle)) {
    style.borderStyle = borderStyle;
  }

  const resizeMode = source.resizeMode ?? child.props.resizeMode;
  if (typeof resizeMode === "string" && RESIZE_MODES.has(resizeMode)) {
    style.resizeMode = resizeMode;
  }

  const shadowOffset = source.shadowOffset;
  if (shadowOffset != null && typeof shadowOffset === "object") {
    const { width, height } = shadowOffset as Record<string, unknown>;
    if (
      typeof width === "number" &&
      Number.isFinite(width) &&
      typeof height === "number" &&
      Number.isFinite(height)
    ) {
      style.shadowOffset = { width, height };
    }
  }

  return style;
}

export function prepareNode(
  node: SharedElementNode | null | undefined,
  platform: typeof Platform.OS = Platform.OS,
): PreparedSharedElementNode {
  if (!node) {
    return {
      nodeHandle: 0,
      surfaceId: 0,
      mountGeneration: 0,
      isParent: false,
      captureMode: nativeCaptureMode.default,
      hierarchyCapturePixelBudget: 0,
      nodeStyle: "",
    };
  }

  return {
    nodeHandle: node.nodeHandle,
    surfaceId: node.surfaceId ?? 0,
    mountGeneration: node.mountGeneration ?? 0,
    isParent: node.isParent,
    captureMode: nativeCaptureMode[node.captureMode ?? "default"],
    hierarchyCapturePixelBudget:
      node.captureMode === "hierarchy"
        ? normalizeHierarchyCapturePixelBudget(node.hierarchyCapturePixelBudget)
        : 0,
    nodeStyle:
      platform === "android" || platform === "ios"
        ? JSON.stringify(nativeNodeStyle(node))
        : "",
  };
}
