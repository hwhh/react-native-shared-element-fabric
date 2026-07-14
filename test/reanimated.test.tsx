import * as React from "react";
import { act, create, type ReactTestRenderer } from "react-test-renderer";

import { ReanimatedSharedElementTransition } from "../src/reanimated";

jest.mock("react-native-reanimated", () => ({
  __esModule: true,
  default: {
    createAnimatedComponent: (component: React.ElementType) => component,
  },
  useAnimatedProps: (updater: () => unknown) => updater(),
}));

jest.mock("../src/RNSharedElementTransitionView", () => ({
  RNSharedElementTransitionView: "RNSharedElementTransition",
}));

describe("Reanimated transition adapter", () => {
  it("forwards inactive as an ordinary native prop", () => {
    const progress = { value: 0.25 } as never;
    let renderer: ReactTestRenderer | undefined;

    act(() => {
      renderer = create(
        <ReanimatedSharedElementTransition
          active
          progress={progress}
          transitionId={41}
        />,
      );
    });

    const native = () =>
      renderer!.root.findByType("RNSharedElementTransition" as never);
    expect(native().props.active).toBe(true);
    expect(native().props.animatedProps).toEqual({ nodePosition: 0.25 });
    expect(Object.keys(native().props.animatedProps)).toEqual([
      "nodePosition",
    ]);

    act(() => {
      renderer!.update(
        <ReanimatedSharedElementTransition
          active={false}
          progress={progress}
          transitionId={41}
        />,
      );
    });

    expect(native().props.active).toBe(false);
    expect(native().props.animatedProps).toEqual({ nodePosition: 0.25 });

    act(() => renderer!.unmount());
  });
});
