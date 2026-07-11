import * as React from "react";
import { View, findNodeHandle, ViewProps } from "react-native";

import { SharedElementNode } from "./types";

export type SharedElementProps = ViewProps & {
  children: React.ReactNode;
  onNode: (node: SharedElementNode | null) => void;
};

export function nodeFromRef(
  ref: any,
  isParent?: boolean,
  parentInstance?: any
): SharedElementNode | null {
  const nodeHandle = ref ? findNodeHandle(ref) : undefined;
  return nodeHandle
    ? {
        ref,
        nodeHandle,
        isParent: isParent || false,
        parentInstance,
      }
    : null;
}

export class SharedElement extends React.Component<SharedElementProps> {
  componentDidUpdate(prevProps: SharedElementProps) {
    if (!prevProps.onNode && this.props.onNode && this._node) {
      this.props.onNode(this._node);
    }
  }

  private _node: SharedElementNode | null = null;

  private onSetRef = (ref: any) => {
    this._node = nodeFromRef(ref, true, this);
    if (this.props.onNode) {
      this.props.onNode(this._node);
    }
  };

  render() {
    const {
      onNode, //eslint-disable-line @typescript-eslint/no-unused-vars
      children,
      ...otherProps
    } = this.props;
    // Inject collapsable={false} into the child: Fabric view-flattening
    // otherwise splits the child into sibling fragments (background view +
    // hoisted content views) inside our wrapper, so the resolved node's native
    // subtree loses its content and the clone flies blank/style-only.
    const child = React.Children.count(children) === 1 ? React.Children.only(children) : null;
    const content =
      child && React.isValidElement(child) && typeof child.type !== "string"
        ? React.cloneElement(child as React.ReactElement<any>, { collapsable: false })
        : children;
    return (
      <View ref={this.onSetRef} collapsable={false} {...otherProps}>
        {content}
      </View>
    );
  }
}
