import { RNSharedElementContent } from "./RNSharedElementContent.web";
import { RNSharedElementNodeManager } from "./RNSharedElementNodeManager.web";
import { RNSharedElementStyle } from "./RNSharedElementStyle.web";
import { RNSharedElementTransitionItem } from "./RNSharedElementTransitionItem.web";
// import { RNSharedElementNode } from "./RNSharedElementNode";
import { RNSharedElementView } from "./RNSharedElementView.web";
import { Rect } from "./Rect.web";
import { endpointRequiresContent } from "../internal/endpointContentPolicy";
import {
  RNSharedElementAnimation,
  RNSharedElementCaptureMode,
  RNSharedElementMoveContent,
  RNSharedElementResize,
  RNSharedElementAlign,
} from "./types";
import type { IHTMLElement, RNSharedElementNodeConfig } from "./types";

export class RNSharedElementTransition {
  private readonly items: [
    RNSharedElementTransitionItem,
    RNSharedElementTransitionItem,
  ] = [
    new RNSharedElementTransitionItem(
      RNSharedElementNodeManager.getInstance(),
      "start",
    ),
    new RNSharedElementTransitionItem(
      RNSharedElementNodeManager.getInstance(),
      "end",
    ),
  ];
  public animation: RNSharedElementAnimation = RNSharedElementAnimation.Move;
  public moveContent: RNSharedElementMoveContent =
    RNSharedElementMoveContent.Start;
  public resize: RNSharedElementResize = RNSharedElementResize.Auto;
  public align: RNSharedElementAlign = RNSharedElementAlign.Auto;
  public nodePosition: number = 0;
  public concealStart: boolean = true;
  public concealEnd: boolean = true;
  public element: IHTMLElement | null = null;
  private layout: Rect = Rect.empty;
  private views: [RNSharedElementView | null, RNSharedElementView | null] = [
    null,
    null,
  ];

  public destroy() {
    this.element = null;
    this.items.forEach((item) => (item.node = null));
  }

  public setNode(
    end: boolean,
    node: RNSharedElementNodeConfig | null,
    ancestor: RNSharedElementNodeConfig | null,
  ) {
    this.items[end ? 1 : 0].node =
      node && ancestor
        ? RNSharedElementNodeManager.getInstance().acquire(
            node.nodeHandle,
            node.isParent,
            ancestor.nodeHandle,
            node.captureMode === RNSharedElementCaptureMode.Chrome
              ? RNSharedElementCaptureMode.Chrome
              : node.captureMode === RNSharedElementCaptureMode.Hierarchy
                ? RNSharedElementCaptureMode.Hierarchy
                : RNSharedElementCaptureMode.Default,
            node.hierarchyCapturePixelBudget,
          )
        : null;
  }

  public didSetProps() {
    this.requestStylesAndContent();
    this.updateLayout();
    this.updateNodeVisibility();
  }

  private requestStylesAndContent() {
    this.items.forEach((item, index) => {
      if (item.needsStyle) {
        item.needsStyle = false;
        item.node!.requestStyle().then((style) => {
          item.style = style;
          this.updateLayout();
        });
      }
      if (item.needsContent && this.endpointRequiresContent(index)) {
        item.needsContent = false;
        item.node!.requestContent().then((content) => {
          if (!this.endpointRequiresContent(index)) {
            item.needsContent = item.node != null && item.content == null;
            return;
          }
          item.content = content;
          this.updateLayout();
        });
      }
    });
  }

  private endpointRequiresContent(index: number): boolean {
    return endpointRequiresContent(
      this.animation === RNSharedElementAnimation.Move,
      this.moveContent === RNSharedElementMoveContent.End,
      this.items[0].node != null,
      this.items[1].node != null,
      index === 1,
    );
  }

  private updateNodeVisibility() {
    const { items, animation } = this;
    items.forEach((item) => {
      let hidden = !!(
        item.style &&
        (!this.endpointRequiresContent(item.name === "end" ? 1 : 0) ||
          item.content)
      );
      if (hidden && item.name === "start" && !this.concealStart) hidden = false;
      if (hidden && item.name === "end" && !this.concealEnd) hidden = false;
      if (
        hidden &&
        animation === RNSharedElementAnimation.FadeIn &&
        item.name === "start"
      )
        hidden = false;
      if (
        hidden &&
        animation === RNSharedElementAnimation.FadeOut &&
        item.name === "end"
      )
        hidden = false;
      item.hidden = hidden;
    });
  }

  private updateLayout() {
    const {
      element,
      items,
      nodePosition,
      animation /*, animation, resize, align*/,
    } = this;
    if (!element) return;

    // Get parent layout
    this.layout = new Rect(element.getBoundingClientRect());

    // Get styles & content
    const startStyle = items[0].style;
    const endStyle = items[1].style;
    if (!startStyle && !endStyle) return;
    const startContent = items[0].content;
    const endContent = items[1].content;
    const moveUsesEndContent =
      animation === RNSharedElementAnimation.Move &&
      this.endpointRequiresContent(1);
    const renderStart =
      (animation === RNSharedElementAnimation.Move && !moveUsesEndContent) ||
      animation === RNSharedElementAnimation.Fade ||
      animation === RNSharedElementAnimation.FadeOut;
    const renderEnd =
      (animation === RNSharedElementAnimation.Move && moveUsesEndContent) ||
      animation === RNSharedElementAnimation.Fade ||
      animation === RNSharedElementAnimation.FadeIn;
    if (this.views[0]) {
      this.views[0].element.style.display = renderStart ? "" : "none";
    }
    if (this.views[1]) {
      this.views[1].element.style.display = renderEnd ? "" : "none";
    }

    // Get start layout
    const startLayout = startStyle ? startStyle.layout : Rect.empty;
    const startContentLayout = startStyle
      ? RNSharedElementContent.getLayout(
          startLayout,
          startContent,
          startStyle.style.backgroundSize,
        )
      : startLayout;
    //CGRect startVisibleLayout = startStyle ? [self normalizeLayout:[startItem visibleLayoutForAncestor:startAncestor] ancestor:startAncestor] : CGRectZero;
    //UIEdgeInsets startClipInsets = [self getClipInsets:startLayout visibleLayout:startVisibleLayout];

    // Get end layout
    const endLayout = endStyle ? endStyle.layout : Rect.empty;
    const endContentLayout = endStyle
      ? RNSharedElementContent.getLayout(
          endLayout,
          endContent || startContent,
          endStyle.style.backgroundSize,
        )
      : endLayout;

    // Get interpolated layout
    let interpolatedLayout: Rect = startLayout;
    let interpolatedStyle: RNSharedElementStyle = startStyle!;
    let interpolatedContentLayout: Rect = startContentLayout;
    // let interpolatedClipInsets: Rect = Rect.empty;
    if (startStyle && endStyle) {
      interpolatedLayout = RNSharedElementStyle.getInterpolatedLayout(
        startLayout,
        endLayout,
        nodePosition,
      );
      // interpolatedClipInsets = getInterpolatedClipInsets(parentLayout, startClipInsets, startClippedLayout, endClipInsets, endClippedLayout, mNodePosition);
      interpolatedStyle = RNSharedElementStyle.getInterpolatedStyle(
        startStyle,
        endStyle,
        nodePosition,
      );
      interpolatedContentLayout = RNSharedElementStyle.getInterpolatedLayout(
        startContentLayout,
        endContentLayout,
        nodePosition,
      );
    } else if (startStyle) {
      interpolatedLayout = startLayout;
      interpolatedStyle = startStyle;
      interpolatedContentLayout = startContentLayout;
      // interpolatedClipInsets = startClipInsets;
    } else {
      interpolatedLayout = endLayout;
      interpolatedStyle = endStyle!;
      interpolatedContentLayout = endContentLayout;
      // interpolatedClipInsets = endClipInsets;
    }

    if (renderStart) {
      const startOpacity =
        animation === RNSharedElementAnimation.Move
          ? interpolatedStyle.opacity
          : (startStyle ? startStyle.opacity : 1) * (1 - nodePosition);
      this.updateView(
        0,
        interpolatedLayout,
        interpolatedStyle,
        interpolatedContentLayout,
        startLayout,
        startContent,
        startOpacity,
      );
    }
    if (renderEnd) {
      const endOpacity =
        animation === RNSharedElementAnimation.Move
          ? interpolatedStyle.opacity
          : (endStyle ? endStyle.opacity : 1) * nodePosition;
      this.updateView(
        1,
        interpolatedLayout,
        interpolatedStyle,
        interpolatedContentLayout,
        endLayout,
        endContent,
        endOpacity,
      );
    }
  }

  private updateView(
    index: number,
    interpolatedLayout: Rect,
    interpolatedStyle: RNSharedElementStyle,
    interpolatedContentLayout: Rect,
    originalLayout: Rect,
    content: RNSharedElementContent | null,
    opacity: number,
  ) {
    // Find / create view
    let view = this.views[index];
    if (!view) {
      view = new RNSharedElementView();
      this.element!.appendChild(view.element);
      this.views[index] = view;
    }
    view.element.style.display = "";

    // Set resize & align
    view.resize = this.resize;
    view.align = this.align;

    // Set layouts
    view.parentLayout = this.layout;
    view.originalLayout = originalLayout;
    view.layout = interpolatedLayout;
    view.contentLayout = interpolatedContentLayout;

    // Set style
    view.style = interpolatedStyle;

    // If the content-element does not yet exist, then clone it and add it to the view
    if (!view.contentElement) {
      if (!content || !content.element) return;
      view.contentElement = content.cloneElement();
    }
    view.contentElement!.style.opacity = String(opacity);

    // Update layout
    view.updateLayout();
  }
}
