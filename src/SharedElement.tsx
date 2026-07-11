import * as React from "react";
import type { ViewProps } from "react-native";

import { RNSharedElementHostView } from "./RNSharedElementHostView";
import type { SharedElementNodeEvent } from "./specs/RNSharedElementHostNativeComponent";
import type { SharedElementNode } from "./types";

export { nodeFromRef } from "./nodeFromRef";

export type SharedElementProps = ViewProps &
  Readonly<{
    children: React.ReactNode;
    onNode?: (node: SharedElementNode | null) => void;
  }>;

export class SharedElement extends React.PureComponent<SharedElementProps> {
  private hostRef: React.ElementRef<typeof RNSharedElementHostView> | null = null;
  private registration: SharedElementNodeEvent | null = null;
  private node: SharedElementNode | null = null;

  componentDidUpdate(previous: SharedElementProps) {
    if (previous.onNode !== this.props.onNode && this.node) {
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
      this.node?.mountGeneration === node?.mountGeneration
    ) {
      return;
    }
    this.node = node;
    this.props.onNode?.(node);
  }

  private updateNode() {
    const ref = this.hostRef;
    const registration = this.registration;
    if (!ref || !registration) {
      this.publish(null);
      return;
    }
    this.publish({
      ref,
      nodeHandle: registration.nodeHandle,
      surfaceId: registration.surfaceId,
      mountGeneration: registration.mountGeneration,
      isParent: true,
    });
  }

  private onSetRef = (
    ref: React.ElementRef<typeof RNSharedElementHostView> | null
  ) => {
    this.hostRef = ref;
    if (!ref) this.registration = null;
    this.updateNode();
  };

  private onSharedElementNode = (event: {
    nativeEvent: SharedElementNodeEvent;
  }) => {
    this.registration = event.nativeEvent;
    this.updateNode();
  };

  render() {
    const { onNode: _onNode, children, ...viewProps } = this.props;
    return (
      <RNSharedElementHostView
        {...viewProps}
        ref={this.onSetRef}
        collapsable={false}
        onSharedElementNode={this.onSharedElementNode}
      >
        {children}
      </RNSharedElementHostView>
    );
  }
}
