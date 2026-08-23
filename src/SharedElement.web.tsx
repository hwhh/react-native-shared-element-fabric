import * as React from "react";
import { View } from "react-native";
import type { ViewProps } from "react-native";

import { nodeFromRef } from "./nodeFromRef";
import type { NativeNodeRef } from "./nodeFromRef";
import { normalizeHierarchyCapturePixelBudget } from "./internal/capturePixelBudget";
import type { SharedElementCaptureMode, SharedElementNode } from "./types";

export { nodeFromRef } from "./nodeFromRef";

export type SharedElementProps = ViewProps &
  Readonly<{
    children: React.ReactNode;
    onNode?: (node: SharedElementNode | null) => void;
    captureMode?: SharedElementCaptureMode;
    hierarchyCapturePixelBudget?: number;
  }>;

function hierarchyCapturePixelBudget(props: SharedElementProps): number {
  return props.captureMode === "hierarchy"
    ? normalizeHierarchyCapturePixelBudget(props.hierarchyCapturePixelBudget)
    : 0;
}

export class SharedElement extends React.PureComponent<SharedElementProps> {
  private hostRef: React.ElementRef<typeof View> | null = null;
  private node: SharedElementNode | null = null;

  componentDidUpdate(previous: SharedElementProps) {
    if (previous.onNode !== this.props.onNode && this.node) {
      previous.onNode?.(null);
    }
    if (
      previous.captureMode !== this.props.captureMode ||
      hierarchyCapturePixelBudget(previous) !==
        hierarchyCapturePixelBudget(this.props)
    ) {
      this.updateNode();
    } else if (previous.onNode !== this.props.onNode && this.node) {
      this.props.onNode?.(this.node);
    }
  }

  componentWillUnmount() {
    this.publish(null);
  }

  private publish(node: SharedElementNode | null) {
    if (
      this.node?.nodeHandle === node?.nodeHandle &&
      this.node?.surfaceId === node?.surfaceId &&
      this.node?.mountGeneration === node?.mountGeneration &&
      this.node?.captureMode === node?.captureMode &&
      this.node?.hierarchyCapturePixelBudget ===
        node?.hierarchyCapturePixelBudget
    ) {
      return;
    }
    this.node = node;
    this.props.onNode?.(node);
  }

  private updateNode() {
    const node = nodeFromRef(this.hostRef as NativeNodeRef, true, this);
    this.publish(
      node
        ? {
            ...node,
            captureMode: this.props.captureMode ?? "default",
            hierarchyCapturePixelBudget: hierarchyCapturePixelBudget(
              this.props,
            ),
          }
        : null,
    );
  }

  private onSetRef = (ref: React.ElementRef<typeof View> | null) => {
    this.hostRef = ref;
    this.updateNode();
  };

  render() {
    const {
      onNode: _onNode,
      captureMode: _captureMode,
      hierarchyCapturePixelBudget: _hierarchyCapturePixelBudget,
      children,
      ...viewProps
    } = this.props;
    return (
      <View {...viewProps} ref={this.onSetRef} collapsable={false}>
        {children}
      </View>
    );
  }
}
