import * as React from "react";
import { View, findNodeHandle } from "react-native";

import {
  RNSharedElementTransition,
} from "./web/index.web";
import type {
  RNSharedElementAlign,
  RNSharedElementAnimation,
  RNSharedElementMoveContent,
  RNSharedElementNodeConfig,
  RNSharedElementResize,
} from "./web/index.web";

type PropsType = {
  startNode: {
    node: RNSharedElementNodeConfig | null;
    ancestor: RNSharedElementNodeConfig | null;
  };
  endNode: {
    node: RNSharedElementNodeConfig | null;
    ancestor: RNSharedElementNodeConfig | null;
  };
  nodePosition: number;
  concealStart: boolean;
  concealEnd: boolean;
  animation: RNSharedElementAnimation;
  moveContent: RNSharedElementMoveContent;
  resize: RNSharedElementResize;
  align: RNSharedElementAlign;
  //onMeasure?: (event: SharedElementOnMeasureEvent) => void;
};
type StateType = {
  transition: RNSharedElementTransition;
};

export class RNSharedElementTransitionView extends React.Component<
  PropsType,
  StateType
> {
  state = {
    transition: new RNSharedElementTransition(),
  };

  static getDerivedStateFromProps(props: PropsType, state: StateType) {
    const {
      startNode,
      endNode,
      animation,
      moveContent,
      resize,
      align,
      nodePosition,
      concealStart,
      concealEnd,
    } = props;
    const { transition } = state;
    transition.setNode(false, startNode.node, startNode.ancestor);
    transition.setNode(true, endNode.node, endNode.ancestor);
    transition.nodePosition = nodePosition;
    transition.concealStart = concealStart;
    transition.concealEnd = concealEnd;
    transition.animation = animation;
    transition.moveContent = moveContent;
    transition.resize = resize;
    transition.align = align;
    transition.didSetProps();
    return null;
  }

  shouldComponentUpdate() {
    return false;
  }

  componentWillUnmount() {
    this.state.transition.destroy();
  }

  private onSetRef = (ref: React.ElementRef<typeof View> | null) => {
    if (!ref) return;
    const element: unknown = findNodeHandle(ref);
    if (!(element instanceof HTMLElement)) return;
    const { transition } = this.state;
    transition.element = element;
  };

  render() {
    // console.log("RNSharedElementTransitionView.render");
    return <View ref={this.onSetRef} />;
  }
}
