import { readFileSync } from "node:fs";

describe("native component contracts", () => {
  it("declares the shared-element host as a Fabric view group", () => {
    const manager = readFileSync(
      "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementHostManager.java",
      "utf8"
    );

    expect(manager).toContain("extends ViewGroupManager<RNSharedElementHostView>");
    expect(manager).not.toContain("extends SimpleViewManager");
  });

  it("commits Android session props atomically after generated setters", () => {
    const manager = readFileSync(
      "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionManager.java",
      "utf8"
    );
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8"
    );

    expect(manager).toContain("view.setPendingTransitionId(transitionId)");
    expect(manager).toContain("view.setPendingActive(active)");
    expect(manager).toContain("view.commitPendingProps()");
    expect(transition).toContain("boolean mSessionCommitted = false");
    expect(transition).not.toContain("void setActive(final boolean active)");
  });

  it("keeps the Fabric transition host frame immutable during progress", () => {
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8"
    );

    expect(transition).toContain("Fabric owns this host's absolute-fill frame");
    expect(transition).not.toContain("super.layout(");
    expect(transition).not.toContain("setTranslationX(parentLayout.left)");
    expect(transition).toContain("canvas.clipRect(mClipBounds)");
    expect(transition).toContain("private void showRenderer()");
    expect(transition).toContain("setLayerType(View.LAYER_TYPE_HARDWARE, null)");
    expect(transition).toContain("setLayerType(View.LAYER_TYPE_NONE, null)");
  });
});
