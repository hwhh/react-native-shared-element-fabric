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

  it("captures iOS composites without mutating the live source layer", () => {
    const node = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const transition = readFileSync(
      "ios/RNSharedElementTransition.m",
      "utf8"
    );

    expect(node).toContain("includesChrome:YES");
    expect(node).not.toContain("layer.backgroundColor = nil");
    expect(node).not.toContain("layer.borderWidth = 0.0f");
    expect(node).not.toContain("layer.shadowOpacity = 0.0f");
    expect(node).not.toContain("_contentCache");
    expect(node).not.toContain("_styleCache");
    expect(node).toContain("_hiddenViewWasHidden = visibilityView.hidden");
    expect(transition).toContain("suppressChrome:contentIncludesChrome");
  });

  it("lets the Android host track desired alpha while native visibility is leased", () => {
    const host = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementHostView.java",
      "utf8"
    );
    const node = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8"
    );

    expect(host).toContain("float requestedAlpha");
    expect(host).toContain("visibilityLeaseCount > 0 ? 0.0f : alpha");
    expect(host).toContain("super.setAlpha(requestedAlpha)");
    expect(node).toContain("acquireVisibilityLease()");
    expect(node).toContain("releaseVisibilityLease()");
  });

  it("bounds iOS capture retries and makes failure terminal for one session", () => {
    const transition = readFileSync(
      "ios/RNSharedElementTransition.m",
      "utf8"
    );

    expect(transition).toContain("RNSE_CAPTURE_TIMEOUT_SECONDS 1.25");
    expect(transition).toContain('onLifecycle(@"capture-failed", reason)');
    expect(transition).toContain("_failedTransitionId = strongSelf->_transitionId");
    expect(transition).toContain(
      "active && _failedTransitionId == _transitionId"
    );
    expect(transition).toContain("[self cancelPendingRequests]");
    expect(transition).toContain("endItem.node != nil && ![self isItemReady:endItem]");
  });

  it("captures immutable Android session content before entering the frame loop", () => {
    const content = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementContent.java",
      "utf8"
    );
    const node = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8"
    );
    const drawable = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementDrawable.java",
      "utf8"
    );

    expect(content).toContain("final Bitmap bitmap");
    expect(content).toContain("Bitmap.Config.ARGB_8888, false");
    expect(content).not.toContain("View view;");
    expect(node).not.toContain("mContentCache");
    expect(node).not.toContain("mStyleCache");
    expect(drawable).not.toContain("ReactImageView");
    expect(drawable).not.toContain("GenericDraweeHierarchy");
    expect(drawable).not.toContain("mContent.view");
    expect(drawable).toContain("shouldDrawInterpolatedChrome()");
  });

  it("uses one reusable Android frame state and bounded endpoint capture deadlines", () => {
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8"
    );

    expect(transition).toContain("new RNSharedElementFrameState()");
    expect(transition).toContain("RNSharedElementGeometry.evaluateInto(");
    expect(transition).toContain("mFrameState.clipsContent");
    expect(transition).toContain("CAPTURE_TIMEOUT_MS = 1_250L");
    expect(transition).toContain('emitLifecycle("capture-failed", reason)');
    expect(transition).toContain("mCaptureFailureLatched");
    expect(transition).not.toContain("RNSharedElementStyle.getInterpolatedLayout(");
    expect(transition).not.toContain("RNSharedElementStyle.getInterpolatedStyle(");
  });
});
