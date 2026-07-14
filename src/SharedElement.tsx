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
  private hostRef: React.ElementRef<typeof RNSharedElementHostView> | null =
    null;
  private registration: SharedElementNodeEvent | null = null;
  private registrationHostRef: React.ElementRef<
    typeof RNSharedElementHostView
  > | null = null;
  private node: SharedElementNode | null = null;

  componentDidUpdate(previous: SharedElementProps) {
    if (previous.onNode !== this.props.onNode && this.node) {
      previous.onNode?.(null);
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
      // Fabric can flatten a styled empty child into this host. Preserve the
      // declarative child props as a platform-neutral capture fallback.
      parentInstance: this,
    });
  }

  private onSetRef = (
    ref: React.ElementRef<typeof RNSharedElementHostView> | null,
  ) => {
    // React Activity disconnects refs and class layout lifecycles while
    // preserving the component and native host for later reactivation. Keep
    // the exact registration through that temporary null, but never apply it
    // to a different host instance (which must publish its own generation).
    if (ref) {
      if (
        this.registrationHostRef != null &&
        this.registrationHostRef !== ref
      ) {
        this.registration = null;
        this.registrationHostRef = null;
      } else if (this.registration && this.registrationHostRef == null) {
        // Native may publish during Fabric finalization before React attaches
        // the public ref. Bind that still-unowned exact registration to the
        // first host; subsequent replacement refs remain ineligible.
        this.registrationHostRef = ref;
      }
    }
    this.hostRef = ref;
    this.updateNode();
  };

  private onSharedElementNode = (event: {
    nativeEvent: SharedElementNodeEvent;
  }) => {
    const registration = event.nativeEvent;
    // Native hosts also publish a zero identity when Fabric detaches them
    // without unmounting this React component (for example clipped list rows).
    // Never leave the last mounted generation available to a coordinator.
    this.registration =
      registration.nodeHandle > 0 &&
      registration.surfaceId > 0 &&
      registration.mountGeneration > 0
        ? registration
        : null;
    this.registrationHostRef = this.registration
      ? this.hostRef ?? this.registrationHostRef
      : null;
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
