import * as React from "react";
import { View } from "react-native";
import type { ViewProps } from "react-native";

import { nodeFromRef } from "./nodeFromRef";
import type { NativeNodeRef } from "./nodeFromRef";
import type { SharedElementNode } from "./types";

export { nodeFromRef } from "./nodeFromRef";

export type SharedElementProps = ViewProps &
  Readonly<{
    children: React.ReactNode;
    onNode?: (node: SharedElementNode | null) => void;
  }>;

export class SharedElement extends React.PureComponent<SharedElementProps> {
  private node: SharedElementNode | null = null;

  componentDidUpdate(previous: SharedElementProps) {
    if (previous.onNode !== this.props.onNode && this.node) {
      this.props.onNode?.(this.node);
    }
  }

  private onSetRef = (ref: React.ElementRef<typeof View> | null) => {
    this.node = nodeFromRef(ref as NativeNodeRef, true, this);
    this.props.onNode?.(this.node);
  };

  render() {
    const { onNode: _onNode, children, ...viewProps } = this.props;
    return (
      <View {...viewProps} ref={this.onSetRef} collapsable={false}>
        {children}
      </View>
    );
  }
}
