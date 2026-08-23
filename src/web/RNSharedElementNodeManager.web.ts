import { RNSharedElementNode } from "./RNSharedElementNode.web";
import type { RNSharedElementCaptureMode, IHTMLElement } from "./types";

export class RNSharedElementNodeManager {
  private nodes = new Map<HTMLElement, Map<string, RNSharedElementNode>>();
  private elementIdentities = new WeakMap<HTMLElement, number>();
  private nextElementIdentity = 1;
  private static instance: RNSharedElementNodeManager;

  static getInstance(): RNSharedElementNodeManager {
    if (!RNSharedElementNodeManager.instance) {
      RNSharedElementNodeManager.instance = new RNSharedElementNodeManager();
    }
    return RNSharedElementNodeManager.instance;
  }

  acquire(
    domNode: IHTMLElement,
    isParent: boolean,
    ancestorDomNode: IHTMLElement,
    captureMode: RNSharedElementCaptureMode,
    hierarchyCapturePixelBudget: number,
  ): RNSharedElementNode {
    const cacheKey = `${isParent ? 1 : 0}:${captureMode}:${hierarchyCapturePixelBudget}:${this.identityFor(
      ancestorDomNode,
    )}`;
    let nodeMap = this.nodes.get(domNode);
    let node = nodeMap?.get(cacheKey);
    if (node) {
      node.addRef();
      return node;
    }
    node = new RNSharedElementNode(
      domNode,
      isParent,
      ancestorDomNode,
      captureMode,
      hierarchyCapturePixelBudget,
      cacheKey,
    );
    if (!nodeMap) {
      nodeMap = new Map();
      this.nodes.set(domNode, nodeMap);
    }
    nodeMap.set(cacheKey, node);
    return node;
  }

  release(node: RNSharedElementNode) {
    const refCount = node.releaseRef();
    if (!refCount) {
      const nodeMap = this.nodes.get(node.domNode);
      nodeMap?.delete(node.cacheKey);
      if (nodeMap?.size === 0) this.nodes.delete(node.domNode);
    }
    return refCount;
  }

  private identityFor(element: HTMLElement): number {
    const identity = this.elementIdentities.get(element);
    if (identity) return identity;
    const nextIdentity = this.nextElementIdentity++;
    this.elementIdentities.set(element, nextIdentity);
    return nextIdentity;
  }
}
