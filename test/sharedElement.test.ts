import { SharedElement, type SharedElementProps } from "../src/SharedElement";
import type { SharedElementNode } from "../src/types";

describe("SharedElement registration ownership", () => {
  it("clears the previous callback before transferring a mounted node", () => {
    const previousOwner = jest.fn();
    const nextOwner = jest.fn();
    const previous: SharedElementProps = {
      children: null,
      onNode: previousOwner,
    };
    const component = new SharedElement({
      children: null,
      onNode: nextOwner,
    });
    const node: SharedElementNode = {
      ref: null,
      nodeHandle: 42,
      surfaceId: 7,
      mountGeneration: 3,
      isParent: true,
    };
    (component as unknown as { node: SharedElementNode }).node = node;

    component.componentDidUpdate(previous);

    expect(previousOwner).toHaveBeenCalledWith(null);
    expect(nextOwner).toHaveBeenCalledWith(node);
  });

  it("restores the same exact identity after a native-only re-attach", () => {
    const onNode = jest.fn();
    const component = new SharedElement({ children: null, onNode });
    const hostRef = {};
    const instance = component as unknown as {
      onSetRef(ref: unknown): void;
      onSharedElementNode(event: {
        nativeEvent: {
          nodeHandle: number;
          surfaceId: number;
          mountGeneration: number;
        };
      }): void;
    };

    instance.onSetRef(hostRef);
    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 164, surfaceId: 1, mountGeneration: 4 },
    });
    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 0, surfaceId: 0, mountGeneration: 0 },
    });
    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 164, surfaceId: 1, mountGeneration: 4 },
    });

    expect(onNode).toHaveBeenNthCalledWith(
      1,
      expect.objectContaining({
        ref: hostRef,
        nodeHandle: 164,
        surfaceId: 1,
        mountGeneration: 4,
      }),
    );
    expect(onNode).toHaveBeenNthCalledWith(2, null);
    expect(onNode).toHaveBeenNthCalledWith(
      3,
      expect.objectContaining({
        ref: hostRef,
        nodeHandle: 164,
        surfaceId: 1,
        mountGeneration: 4,
      }),
    );
  });

  it("republishes an exact registration when React Activity reconnects the same host ref", () => {
    const onNode = jest.fn();
    const component = new SharedElement({ children: null, onNode });
    const hostRef = {};
    const instance = component as unknown as {
      onSetRef(ref: unknown): void;
      onSharedElementNode(event: {
        nativeEvent: {
          nodeHandle: number;
          surfaceId: number;
          mountGeneration: number;
        };
      }): void;
    };

    instance.onSetRef(hostRef);
    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 164, surfaceId: 1, mountGeneration: 4 },
    });
    component.componentWillUnmount();
    instance.onSetRef(null);
    instance.onSetRef(hostRef);

    expect(onNode).toHaveBeenNthCalledWith(
      1,
      expect.objectContaining({
        ref: hostRef,
        nodeHandle: 164,
        surfaceId: 1,
        mountGeneration: 4,
      }),
    );
    expect(onNode).toHaveBeenNthCalledWith(2, null);
    expect(onNode).toHaveBeenNthCalledWith(
      3,
      expect.objectContaining({
        ref: hostRef,
        nodeHandle: 164,
        surfaceId: 1,
        mountGeneration: 4,
      }),
    );
  });

  it("does not transfer a retained Activity registration to a replacement host ref", () => {
    const onNode = jest.fn();
    const component = new SharedElement({ children: null, onNode });
    const firstHostRef = {};
    const replacementHostRef = {};
    const instance = component as unknown as {
      onSetRef(ref: unknown): void;
      onSharedElementNode(event: {
        nativeEvent: {
          nodeHandle: number;
          surfaceId: number;
          mountGeneration: number;
        };
      }): void;
    };

    instance.onSetRef(firstHostRef);
    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 164, surfaceId: 1, mountGeneration: 4 },
    });
    component.componentWillUnmount();
    instance.onSetRef(null);
    instance.onSetRef(replacementHostRef);

    expect(onNode).toHaveBeenCalledTimes(2);
    expect(onNode).toHaveBeenLastCalledWith(null);

    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 205, surfaceId: 1, mountGeneration: 5 },
    });
    expect(onNode).toHaveBeenNthCalledWith(
      3,
      expect.objectContaining({
        ref: replacementHostRef,
        nodeHandle: 205,
        surfaceId: 1,
        mountGeneration: 5,
      }),
    );
  });

  it("binds a valid native registration that arrives before the first host ref", () => {
    const onNode = jest.fn();
    const component = new SharedElement({ children: null, onNode });
    const hostRef = {};
    const instance = component as unknown as {
      onSetRef(ref: unknown): void;
      onSharedElementNode(event: {
        nativeEvent: {
          nodeHandle: number;
          surfaceId: number;
          mountGeneration: number;
        };
      }): void;
    };

    instance.onSharedElementNode({
      nativeEvent: { nodeHandle: 164, surfaceId: 1, mountGeneration: 4 },
    });
    expect(onNode).not.toHaveBeenCalled();

    instance.onSetRef(hostRef);
    expect(onNode).toHaveBeenCalledWith(
      expect.objectContaining({
        ref: hostRef,
        nodeHandle: 164,
        surfaceId: 1,
        mountGeneration: 4,
      }),
    );
  });

  it("publishes the declarative parent for cross-platform style capture", () => {
    const onNode = jest.fn();
    const component = new SharedElement({ children: null, onNode });
    const internals = component as unknown as {
      hostRef: object;
      registration: {
        nodeHandle: number;
        surfaceId: number;
        mountGeneration: number;
      };
      updateNode(): void;
    };
    internals.hostRef = {};
    internals.registration = {
      nodeHandle: 42,
      surfaceId: 7,
      mountGeneration: 3,
    };

    internals.updateNode();

    expect(onNode).toHaveBeenCalledWith(
      expect.objectContaining({ parentInstance: component }),
    );
  });
});
