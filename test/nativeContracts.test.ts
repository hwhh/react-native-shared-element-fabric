import { readFileSync } from "node:fs";

describe("native component contracts", () => {
  it("implements the generated Android TurboModule spec", () => {
    const module = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementModule.java",
      "utf8",
    );

    expect(module).toContain(
      "extends NativeRNSharedElementTransitionModuleSpec",
    );
    expect(module).toContain(
      "@ReactModule(name = NativeRNSharedElementTransitionModuleSpec.NAME)",
    );
    expect(module).not.toContain("ReactContextBaseJavaModule");
  });

  it("declares the shared-element host as a Fabric view group", () => {
    const manager = readFileSync(
      "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementHostManager.java",
      "utf8",
    );

    expect(manager).toContain(
      "extends ViewGroupManager<RNSharedElementHostView>",
    );
    expect(manager).not.toContain("extends SimpleViewManager");
  });

  it("treats native-only detach as temporary unavailability", () => {
    const sharedElement = readFileSync("src/SharedElement.tsx", "utf8");
    const iosHost = readFileSync(
      "ios/RNSharedElementHostComponentView.mm",
      "utf8",
    );
    const androidHost = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementHostView.java",
      "utf8",
    );

    expect(sharedElement).toContain("registration.nodeHandle > 0");
    expect(sharedElement).toContain("registration.mountGeneration > 0");
    expect(iosHost).toContain("event.nodeHandle = 0");
    expect(iosHost).toContain("event.mountGeneration = 0");
    expect(iosHost).toContain("rnse_clearVisibilityLeases");
    const detached = androidHost.slice(
      androidHost.indexOf("protected void onDetachedFromWindow()"),
      androidHost.indexOf("void dispose()"),
    );
    expect(detached).toContain("scheduleRegistrationClear()");
    expect(detached).not.toContain("clearVisibilityLeases()");
    expect(detached).not.toContain("releaseRegistration()");
    expect(detached).not.toContain("registry.unregister");
    expect(androidHost).toContain("new Handler(Looper.getMainLooper())");
    const scheduledClear = androidHost.slice(
      androidHost.indexOf("private void scheduleRegistrationClear()"),
      androidHost.indexOf("private void clearRegistrationIfDetached()"),
    );
    expect(scheduledClear).toContain(
      "uiHandler.removeCallbacks(clearRegistrationEvent)",
    );
    expect(scheduledClear).toContain("uiHandler.post(clearRegistrationEvent)");
    expect(androidHost).toContain(
      "if (!isAttachedToWindow()) clearPublishedRegistration()",
    );
    const register = androidHost.slice(
      androidHost.indexOf("private void registerAndScheduleEmit()"),
      androidHost.indexOf("private void scheduleRegistrationClear()"),
    );
    expect(register).toContain(
      "uiHandler.removeCallbacks(clearRegistrationEvent)",
    );
    const dispose = androidHost.slice(
      androidHost.indexOf("void dispose()"),
      androidHost.indexOf("public void setAlpha"),
    );
    expect(dispose).toContain(
      "uiHandler.removeCallbacks(clearRegistrationEvent)",
    );
    expect(dispose).toContain("releaseRegistrationWithoutPublishing()");
    expect(dispose).not.toContain("clearPublishedRegistration()");
    expect(dispose).not.toContain("releaseRegistration()");
    expect(androidHost).toContain(
      "registry.unregister(surfaceId, reactTag, generation",
    );
  });

  it("publishes Android re-attach identities after the Fabric mount batch", () => {
    const host = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementHostView.java",
      "utf8",
    );

    const register = host.indexOf("generation = registry.register");
    const defer = host.indexOf("post(emitRegistrationEvent)");
    const dispatch = host.indexOf(
      "dispatcher.dispatchEvent(new OnSharedElementNodeEvent",
    );

    expect(register).toBeGreaterThan(-1);
    expect(defer).toBeGreaterThan(register);
    expect(dispatch).toBeGreaterThan(defer);
    expect(host).toContain("removeCallbacks(emitRegistrationEvent)");
    expect(host).toContain("emittedGeneration == generation");
    expect(host).toContain("!isAttachedToWindow()");
    expect(host).toContain("Window attachment is availability, not identity");
    expect(host).toContain("if (generation == 0)");
  });

  it("commits Android session props atomically after generated setters", () => {
    const manager = readFileSync(
      "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionManager.java",
      "utf8",
    );
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );

    expect(manager).toContain("view.setPendingTransitionId(transitionId)");
    expect(manager).toContain("view.setPendingActive(active)");
    expect(manager).toContain("view.setPendingRetainCapture(retainCapture)");
    expect(manager).toContain(
      "view.setPendingRefreshRetainedEnd(refreshRetainedEnd)",
    );
    expect(manager).toContain("view.setPendingConcealStart(concealStart)");
    expect(manager).toContain("view.setPendingConcealEnd(concealEnd)");
    expect(manager).toContain("view.setPendingAnimation(");
    expect(manager).toContain("view.setPendingMoveContent(");
    expect(manager).toContain("view.commitPendingProps()");
    expect(transition).toContain("boolean mSessionCommitted = false");
    expect(transition).toContain("boolean mRetainCapture = false");
    expect(transition).toContain("boolean mConcealStart = true");
    expect(transition).toContain("boolean mConcealEnd = true");
    expect(transition).not.toContain("void setActive(final boolean active)");
  });

  it("selects MOVE pixel ownership explicitly and identically on both platforms", () => {
    const spec = readFileSync(
      "src/specs/RNSharedElementTransitionNativeComponent.ts",
      "utf8",
    );
    const renderer = readFileSync(
      "src/internal/SharedElementTransitionRenderer.tsx",
      "utf8",
    );
    const iosComponent = readFileSync(
      "ios/RNSharedElementTransitionComponentView.mm",
      "utf8",
    );
    const iosTransition = readFileSync(
      "ios/RNSharedElementTransition.m",
      "utf8",
    );
    const androidManager = readFileSync(
      "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionManager.java",
      "utf8",
    );
    const androidTransition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );

    expect(spec).toContain("moveContent?: WithDefault<Int32, 0>");
    expect(renderer).toContain('moveContent = "start"');
    expect(renderer).toContain(
      "moveContent={nativeMoveContentType[moveContent]}",
    );
    expect(iosComponent).toContain(
      "moveContent:(RNSharedElementMoveContent)newProps.moveContent",
    );
    expect(iosTransition).toContain("RNSharedElementMoveUsesEndContent(");
    expect(iosTransition).toContain("RNSharedElementEndpointRequiresContent(");
    expect(iosTransition).toMatch(
      /contentView1\.frame = moveUsesEndContent\s*\? geometryFrame\.endContent\s*: geometryFrame\.startContent/,
    );
    expect(androidManager).toContain("RNSharedElementMoveContent.values()");
    expect(androidTransition).toContain(
      "mMoveContent = RNSharedElementMoveContent.START",
    );
    expect(androidTransition).toContain("endpointRequiresContent(");
    expect(androidTransition).toContain(
      "mAnimation == RNSharedElementAnimation.MOVE && moveUsesEndContent",
    );
  });

  it("carries hierarchy and chrome capture as explicit endpoint identity fields", () => {
    const spec = readFileSync(
      "src/specs/RNSharedElementTransitionNativeComponent.ts",
      "utf8",
    );
    const props = readFileSync("src/internal/transitionProps.ts", "utf8");
    const iosComponent = readFileSync(
      "ios/RNSharedElementTransitionComponentView.mm",
      "utf8",
    );
    const iosNode = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const androidManager = readFileSync(
      "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionManager.java",
      "utf8",
    );
    const androidKey = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNodeKey.java",
      "utf8",
    );
    const androidContent = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementContent.java",
      "utf8",
    );
    const androidNode = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );
    const renderer = readFileSync(
      "src/internal/SharedElementTransitionRenderer.tsx",
      "utf8",
    );
    const webNode = readFileSync("src/web/RNSharedElementNode.web.ts", "utf8");
    const webContent = readFileSync(
      "src/web/RNSharedElementContent.web.ts",
      "utf8",
    );
    const webManager = readFileSync(
      "src/web/RNSharedElementNodeManager.web.ts",
      "utf8",
    );

    expect(spec).toContain("captureMode: Int32");
    expect(spec).toContain("hierarchyCapturePixelBudget: Int32");
    expect(props).toContain('nativeCaptureMode[node.captureMode ?? "default"]');
    expect(iosComponent).toContain(
      "captureMode:(RNSharedElementCaptureMode)captureMode",
    );
    expect(iosComponent).toContain(
      "hierarchyCapturePixelBudget:(int32_t)hierarchyCapturePixelBudget",
    );
    expect(iosNode).toContain(
      "_nodeKey.captureMode == RNSharedElementCaptureModeHierarchy",
    );
    expect(iosNode).toContain(
      "_nodeKey.captureMode == RNSharedElementCaptureModeChrome",
    );
    expect(iosNode).toContain("RNSharedElementCaptureChrome()");
    expect(iosNode).toContain("includesChrome:NO");
    expect(androidManager).toContain(
      'nodeMap.hasKey("captureMode") ? nodeMap.getInt("captureMode") : 0',
    );
    expect(androidManager).toContain(
      'nodeMap.hasKey("hierarchyCapturePixelBudget")',
    );
    expect(androidKey).toContain("captureMode == other.captureMode");
    expect(androidKey).toContain(
      "hierarchyCapturePixelBudget == other.hierarchyCapturePixelBudget",
    );
    expect(androidContent).toContain(
      "captureMode == RNSharedElementCaptureMode.HIERARCHY",
    );
    expect(androidContent).toContain(
      "captureMode == RNSharedElementCaptureMode.CHROME",
    );
    expect(androidContent).toContain(
      "captureSnapshot(view, RNSharedElementContentMetadata.leafSnapshot())",
    );
    expect(androidContent).toContain("RNSharedElementContentMetadata.plain()");
    expect(androidContent).toMatch(
      /RNSharedElementCaptureMode\.CHROME[\s\S]*new RNSharedElementContent\(\s*null,\s*view\.getWidth\(\),\s*view\.getHeight\(\)/,
    );
    expect(androidNode).toContain("RNSharedElementContent.capture(");
    expect(androidNode).toContain("mKey.hierarchyCapturePixelBudget");
    expect(androidNode).toContain(
      "RNSharedElementContent.isReady(view, mKey.captureMode)",
    );
    expect(renderer).toContain('node.captureMode ?? "default"');
    expect(webNode).toContain(
      "this.captureMode !== RNSharedElementCaptureMode.Chrome",
    );
    expect(webContent).toContain("cloneNode(");
    expect(webContent).toContain('clone.style.backgroundImage = "none"');
    expect(webManager).toContain(
      "`${isParent ? 1 : 0}:${captureMode}:${hierarchyCapturePixelBudget}:${this.identityFor(",
    );
  });

  it("keeps chrome capture content-free while leasing the complete endpoint host", () => {
    const iosNode = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const androidNode = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );
    const androidHost = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementHostView.java",
      "utf8",
    );

    const iosVisibility = iosNode.slice(
      iosNode.indexOf("- (UIView*)visibilityView"),
      iosNode.indexOf("- (BOOL)isExactSourceAttached"),
    );
    expect(iosVisibility).toContain(
      "return _isParent ? _sourceView : _resolvedSource.view",
    );
    const androidHide = androidNode.slice(
      androidNode.indexOf("void addHideRef()"),
      androidNode.indexOf("void releaseHideRef()"),
    );
    expect(androidHide).toContain("View sourceView = getExactSourceView()");
    expect(androidHide).toContain(
      "((RNSharedElementHostView) sourceView).acquireVisibilityLease()",
    );
    expect(androidHost).toContain(
      "super.setAlpha(visibilityLeaseCount > 0 ? 0.0f : alpha)",
    );
  });

  it("keeps standard child resolution for chrome while the wrapper owns visibility", () => {
    const iosNode = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const androidNode = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );

    const iosResolution = iosNode.slice(
      iosNode.indexOf("- (void) updateResolvedSource:"),
      iosNode.indexOf("- (UIView*)visibilityView"),
    );
    expect(iosResolution).toContain(
      "_sourceView.subviews.count == 1 ? _sourceView.subviews.firstObject : _sourceView",
    );
    expect(iosResolution).not.toContain("RNSharedElementCaptureModeChrome");

    const androidResolution = androidNode.slice(
      androidNode.indexOf("View getResolvedView()"),
      androidNode.indexOf("private static boolean isDescendantOf"),
    );
    expect(androidResolution).toContain("if (mIsParent)");
    expect(androidResolution).toContain(
      "view = ((ViewGroup) sourceView).getChildAt(0)",
    );
    expect(androidResolution).not.toContain(
      "RNSharedElementCaptureMode.CHROME",
    );
  });

  it("reports chrome through the existing normalized debug content type", () => {
    const iosNode = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const androidMetadata = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementContentMetadata.java",
      "utf8",
    );
    const measure = readFileSync("src/internal/measure.ts", "utf8");

    expect(iosNode).toMatch(
      /RNSharedElementCaptureChrome[\s\S]*type:RNSharedElementContentTypeSnapshotView/,
    );
    expect(androidMetadata).toContain('PLAIN("view")');
    expect(measure).toContain('view: "snapshotView"');
  });

  it("creates independently owned chrome content for concurrent consumers", () => {
    const iosNode = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const androidNode = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );

    const iosCapture = iosNode.slice(
      iosNode.indexOf(
        "if (_nodeKey.captureMode == RNSharedElementCaptureModeHierarchy",
      ),
      iosNode.indexOf("RNSharedElementContent* content;"),
    );
    expect(iosCapture).toContain("index < _contentRequests.count; index++");
    expect(iosCapture).toContain("RNSharedElementCaptureChrome()");
    expect(iosCapture).toContain("didLoadContent:contents[index]");

    const androidCapture = androidNode.slice(
      androidNode.indexOf("ArrayList<RNSharedElementContent> captures ="),
      androidNode.indexOf(
        "// Notify callbacks",
        androidNode.indexOf("ArrayList<RNSharedElementContent> captures ="),
      ),
    );
    expect(androidCapture).toContain(
      "index < mContentRequests.size(); index++",
    );
    expect(androidCapture).toContain("RNSharedElementContent.capture(");
    expect(androidCapture).toContain("mKey.captureMode");
    expect(androidCapture).toContain("mKey.hierarchyCapturePixelBudget");
  });

  it("retains only ready native captures and optionally refreshes attached END symmetrically", () => {
    const spec = readFileSync(
      "src/specs/RNSharedElementTransitionNativeComponent.ts",
      "utf8",
    );
    const iosComponent = readFileSync(
      "ios/RNSharedElementTransitionComponentView.mm",
      "utf8",
    );
    const iosTransition = readFileSync(
      "ios/RNSharedElementTransition.m",
      "utf8",
    );
    const iosItem = readFileSync("ios/RNSharedElementTransitionItem.m", "utf8");
    const androidTransition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );
    const androidItem = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionItem.java",
      "utf8",
    );

    expect(spec).toContain("retainCapture?: WithDefault<boolean, false>");
    expect(spec).toContain("refreshRetainedEnd?: WithDefault<boolean, false>");
    expect(spec).toContain("concealStart?: WithDefault<boolean, true>");
    expect(spec).toContain("concealEnd?: WithDefault<boolean, true>");
    expect(iosComponent).toContain(
      "_transition.retainCapture = newProps.retainCapture",
    );
    expect(iosComponent).toContain(
      "_transition.concealStart = newProps.concealStart",
    );
    expect(iosComponent).toContain(
      "_transition.concealEnd = newProps.concealEnd",
    );
    expect(iosTransition).toContain("BOOL canRetain = _retainCapture");
    expect(iosTransition).toContain("[self isSessionReady]");
    expect(iosTransition).toContain("[self prepareRetainedReactivation]");
    expect(iosTransition).toContain("[self discardCapturedSession]");
    expect(iosTransition).toContain(
      "_refreshRetainedEnd && [endItem refreshForRetainedReactivation]",
    );
    const iosResume = iosTransition.slice(
      iosTransition.lastIndexOf("- (void)prepareRetainedReactivation"),
      iosTransition.lastIndexOf("- (BOOL)isEndpointReadyAtIndex"),
    );
    expect(iosResume).toContain("ITEM_END");
    expect(iosResume).not.toContain("ITEM_START");
    expect(iosItem).toContain("![_node isSourceAttached]");
    expect(iosItem).toContain("[self beginRetainedRefresh]");

    expect(androidTransition).toContain("boolean canRetain = activityChanged");
    expect(androidTransition).toContain("&& isSessionReady()");
    expect(androidTransition).toContain("prepareRetainedReactivation()");
    expect(androidTransition).toContain("discardCapturedSession()");
    expect(androidItem).toContain("!mNode.isSourceAttached()");
    expect(androidItem).toContain("restartSession();");
    const androidResume = androidTransition.slice(
      androidTransition.indexOf("private void prepareRetainedReactivation()"),
      androidTransition.indexOf("private void updateCaptureDeadlines()"),
    );
    expect(androidResume).toContain("Item.END.getValue()");
    expect(androidResume).not.toContain("Item.START.getValue()");
  });

  it("keeps endpoint conceal policies isolated to their visibility leases", () => {
    const iosTransition = readFileSync(
      "ios/RNSharedElementTransition.m",
      "utf8",
    );
    const androidTransition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );
    const iosSetter = iosTransition.slice(
      iosTransition.indexOf("- (void)setConcealStart:"),
      iosTransition.indexOf("- (void)setActive:"),
    );
    const androidVisibility = androidTransition.slice(
      androidTransition.indexOf("private void updateNodeVisibility()"),
      androidTransition.indexOf("private boolean isItemReady"),
    );

    expect(iosSetter).toContain("[self updateNodeVisibility]");
    expect(iosSetter).toContain("_concealStart = concealStart");
    expect(iosSetter).toContain("_concealEnd = concealEnd");
    expect(iosSetter).not.toContain("restartSession");
    expect(iosSetter).not.toContain("requestStylesAndContent");
    expect(iosTransition).toContain(
      "if (item == startItem && !_concealStart) hidden = NO",
    );
    expect(iosTransition).toContain(
      "if (item == endItem && !_concealEnd) hidden = NO",
    );
    expect(androidVisibility).toContain(
      "if (item == startItem && !mConcealStart) hidden = false",
    );
    expect(androidVisibility).toContain(
      "if (item == endItem && !mConcealEnd) hidden = false",
    );
    expect(androidTransition).toContain(
      "if (visibilityPolicyChanged) updateNodeVisibility()",
    );
    expect(androidTransition).toContain("nextConcealEnd != mConcealEnd");
  });

  it("mirrors endpoint conceal policies on the historical web renderer", () => {
    const webTransition = readFileSync(
      "src/web/RNSharedElementTransition.web.ts",
      "utf8",
    );
    const webView = readFileSync(
      "src/RNSharedElementTransitionView.web.tsx",
      "utf8",
    );

    expect(webTransition).toContain("public concealStart: boolean = true");
    expect(webTransition).toContain("public concealEnd: boolean = true");
    expect(webTransition).toContain(
      'item.name === "start" && !this.concealStart',
    );
    expect(webTransition).toContain('item.name === "end" && !this.concealEnd');
    expect(webView).toContain("transition.concealStart = concealStart");
    expect(webView).toContain("transition.concealEnd = concealEnd");
  });

  it("keeps the Fabric transition host frame immutable during progress", () => {
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );

    expect(transition).toContain("Fabric owns this host's absolute-fill frame");
    expect(transition).not.toContain("super.layout(");
    expect(transition).not.toContain("setTranslationX(parentLayout.left)");
    expect(transition).toContain("canvas.clipRect(mClipBounds)");
    expect(transition).toContain("private void showRenderer()");
    expect(transition).toContain(
      "setLayerType(View.LAYER_TYPE_HARDWARE, null)",
    );
    expect(transition).toContain("setLayerType(View.LAYER_TYPE_NONE, null)");
  });

  it("captures iOS composites without committing live chrome mutations", () => {
    const node = readFileSync("ios/RNSharedElementNode.m", "utf8");
    const transition = readFileSync("ios/RNSharedElementTransition.m", "utf8");

    expect(node).toContain("includesChrome:!capturesChildLayers");
    expect(node).toContain("if (!isReactContainer) return NO");
    expect(node).not.toContain("layer.backgroundColor = nil");
    expect(node).not.toContain("layer.borderWidth = 0.0f");
    expect(node).not.toContain("layer.shadowOpacity = 0.0f");
    expect(node).toContain("RNSharedElementRenderLayerWithoutRootOpacity");
    expect(node).toContain("layer.opacity = rootOpacity");
    expect(node).not.toContain("_contentCache");
    expect(node).not.toContain("_styleCache");
    expect(node).toContain("_leasedViewOpacity = visibilityView.layer.opacity");
    expect(node).toContain("visibilityView.layer.opacity = 0.0f");
    expect(node).toContain("isExactSourceAttached");
    expect(node).toContain("rnse_acquireVisibilityLease");
    expect(transition).toContain("applyShadowStyle:interpolatedStyle");
    expect(transition).toContain("background:_chromeStyleView");
    expect(transition).toContain("border:_borderStyleView");
    expect(transition).toContain("startIncludesChrome");
    expect(transition).toContain("endIncludesChrome");
    expect(transition).toContain("self.opaque = NO");
    expect(transition).toContain("self.backgroundColor = UIColor.clearColor");
  });

  it("lets the iOS host track desired opacity while native visibility is leased", () => {
    const host = readFileSync(
      "ios/RNSharedElementHostComponentView.mm",
      "utf8",
    );
    const node = readFileSync("ios/RNSharedElementNode.m", "utf8");

    expect(host).toContain("CGFloat _requestedOpacity");
    expect(host).toContain("- (CGFloat)rnse_requestedOpacity");
    expect(host).toContain("_requestedOpacity = (CGFloat)newViewProps.opacity");
    expect(host).toContain("RNSharedElementSetOpacityWithoutActions");
    expect(host).toContain(
      "RNSharedElementSetOpacityWithoutActions(self.layer, 0.0f)",
    );
    expect(host).toContain(
      "RNSharedElementSetOpacityWithoutActions(self.layer, _requestedOpacity)",
    );
    expect(host).toContain("[super setHidden:YES]");
    expect(node).toContain("rnse_requestedOpacity");
    expect(node).toContain("view == _leasedView");
    expect(node).toContain("style.opacity =");
  });

  it("lets the Android host track desired alpha while native visibility is leased", () => {
    const host = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementHostView.java",
      "utf8",
    );
    const node = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );

    expect(host).toContain("float requestedAlpha");
    expect(host).toContain("float getRequestedAlpha()");
    expect(host).toContain("visibilityLeaseCount > 0 ? 0.0f : alpha");
    expect(host).toContain("super.setAlpha(requestedAlpha)");
    expect(node).toContain("acquireVisibilityLease()");
    expect(node).toContain("releaseVisibilityLease()");
    expect(node).toContain(
      "((RNSharedElementHostView) view).getRequestedAlpha()",
    );
    expect(node).toContain("mHideRefCount > 0 && sourceView == view");
  });

  it("bounds iOS capture retries and makes failure terminal for one session", () => {
    const transition = readFileSync("ios/RNSharedElementTransition.m", "utf8");

    expect(transition).toContain("RNSE_CAPTURE_TIMEOUT_SECONDS 1.25");
    expect(transition).toContain("NSTimeInterval _captureDeadlines[4]");
    expect(transition).toContain(
      "_captureDeadlines[itemIndex] = now + RNSE_CAPTURE_TIMEOUT_SECONDS",
    );
    expect(transition).toContain(
      "earliestDeadline = MIN(earliestDeadline, _captureDeadlines[itemIndex])",
    );
    expect(transition).toContain('onLifecycle(@"capture-failed", reason)');
    expect(transition).toContain("_failedTransitionId = _transitionId");
    expect(transition).toContain(
      "active && _failedTransitionId == _transitionId",
    );
    expect(transition).toContain("[self cancelPendingRequests]");
    expect(transition).toContain(
      "const BOOL configured[] = { _startNodeConfigured, _endNodeConfigured }",
    );
    expect(transition).toContain(
      "if (!configured[endpoint] ||\n        ([self isEndpointReadyAtIndex:itemIndex",
    );
  });

  it("initializes the Fabric iOS engine before installing lifecycle callbacks", () => {
    const component = readFileSync(
      "ios/RNSharedElementTransitionComponentView.mm",
      "utf8",
    );
    const inactive = component.indexOf("_transition.active = NO");
    const lifecycle = component.indexOf("_transition.onLifecycle =");

    expect(inactive).toBeGreaterThan(-1);
    expect(lifecycle).toBeGreaterThan(inactive);
    expect(component).toContain("self.opaque = NO");
    expect(component).toContain("self.backgroundColor = UIColor.clearColor");
  });

  it("captures immutable Android session content before entering the frame loop", () => {
    const content = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementContent.java",
      "utf8",
    );
    const node = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );
    const drawable = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementDrawable.java",
      "utf8",
    );

    expect(content).toContain("final Bitmap bitmap");
    expect(content).toContain("source.copy(Bitmap.Config.ARGB_8888, false)");
    expect(content).not.toContain("freeze(");
    expect(content).toContain("captureCompositeContent");
    expect(content).toContain("findDraweeActualBitmap");
    expect(content).not.toContain("View view;");
    expect(node).not.toContain("mContentCache");
    expect(node).not.toContain("mStyleCache");
    expect(drawable).not.toContain("ReactImageView");
    expect(drawable).not.toContain("GenericDraweeHierarchy");
    expect(drawable).not.toContain("mContent.view");
    expect(drawable).toContain("if (mDrawContent && mContent != null)");
    expect(drawable).not.toContain("metadata.shouldDrawInterpolatedChrome");
    expect(
      readFileSync(
        "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementSurfaceView.java",
        "utf8",
      ),
    ).toContain(
      "One shadow/chrome surface containing two pixel-only endpoint planes",
    );
  });

  it("extracts Android endpoint chrome and image mode from the mounted native view", () => {
    const style = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementStyle.java",
      "utf8",
    );
    const node = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );

    expect(node).toContain(
      "RNSharedElementStyle.applyNativeStyle(view, style)",
    );
    expect(style).toContain(
      "BackgroundStyleApplicator.getBackgroundColor(view)",
    );
    expect(style).toContain("BackgroundStyleApplicator.getBorderWidth(view");
    expect(style).toContain("BackgroundStyleApplicator.getBorderColor(view");
    expect(style).toContain("BackgroundStyleApplicator.getBorderRadius(view");
    expect(style).toContain("BackgroundStyleApplicator.getBorderStyle(view)");
    expect(style).toContain("getActualImageScaleType()");
  });

  it("decodes Android fallback colors through the React Native color contract", () => {
    const style = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementStyle.java",
      "utf8",
    );

    expect(style).toContain(
      "ColorPropConverter.getColor(value, context, fallback)",
    );
    expect(style).toContain("ReadableType.Number");
    expect(style).toContain("ReadableType.Map");
    expect(style).toContain("ReadableType.String");
    expect(style).toContain("config.getType(key)");
    expect(style).toContain("configuredFiniteNumber(config, key)");
    expect(style).toContain("configuredEnum(");
    expect(style).toContain("Double.isNaN(value) || Double.isInfinite(value)");
    expect(style).toContain("catch (RuntimeException ignored)");
    expect(style).not.toContain('config.getInt("backgroundColor")');
    expect(style).not.toContain('config.getInt("borderColor")');
    expect(style).not.toContain('config.getDouble("borderWidth")');
    expect(style).not.toContain('config.getDouble("borderRadius")');
    expect(style).not.toContain('config.getString("borderStyle")');
    expect(style).not.toContain('config.getString("resizeMode")');
  });

  it("uses one reusable Android frame state and bounded endpoint capture deadlines", () => {
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );

    expect(transition).toContain("new RNSharedElementFrameState()");
    expect(transition).toContain("RNSharedElementGeometry.evaluateInto(");
    expect(transition).toContain("mFrameState.clipsContent");
    expect(transition).toContain("CAPTURE_TIMEOUT_MS = 1_250L");
    expect(transition).toContain('queueLifecycle("capture-failed", reason)');
    expect(transition).toContain("mCaptureFailureLatched");
    expect(transition).toContain(
      "mInitialLayoutPassCompleted = true;\n      updateCaptureDeadlines();",
    );
    expect(transition).not.toContain(
      "RNSharedElementStyle.getInterpolatedLayout(",
    );
    expect(transition).not.toContain(
      "RNSharedElementStyle.getInterpolatedStyle(",
    );
  });

  it("queues immutable Android lifecycle snapshots outside Fabric prop transactions", () => {
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );
    const restore = transition.slice(
      transition.indexOf("private void restoreEndpoints(boolean acknowledge)"),
      transition.indexOf("private void showRenderer()"),
    );
    const lifecycle = transition.slice(
      transition.indexOf("private static final class IdentitySnapshot"),
      transition.indexOf("static private RectF getClipInsets"),
    );
    const queue = lifecycle.slice(
      lifecycle.indexOf("private void queueLifecycle("),
      lifecycle.indexOf("private void drainLifecycle()"),
    );
    const drain = lifecycle.slice(
      lifecycle.indexOf("private void drainLifecycle()"),
      lifecycle.indexOf("private void cancelPendingLifecycle()"),
    );
    const cancel = transition.slice(
      transition.indexOf("private void cancelCaptureTracking()"),
      transition.indexOf("private void resetReadiness()"),
    );
    const release = transition.slice(
      transition.indexOf("void releaseData()"),
      transition.indexOf("RNSharedElementNodeManager getNodeManager()"),
    );
    const commit = transition.slice(
      transition.indexOf("void commitPendingProps()"),
      transition.indexOf("private void updateNodeVisibility()"),
    );

    const reveal = restore.indexOf("item.setHidden(false)");
    const hideClone = restore.indexOf("hideRenderer()");
    const markOneShot = restore.indexOf("mRestoredEmitted = true");
    const queueAck = restore.indexOf('queueLifecycle("restored", "")');
    expect(reveal).toBeGreaterThan(-1);
    expect(hideClone).toBeGreaterThan(reveal);
    expect(markOneShot).toBeGreaterThan(hideClone);
    expect(queueAck).toBeGreaterThan(markOneShot);

    const snapshot = queue.indexOf("currentLifecycleSnapshot(phase, reason)");
    const enqueue = queue.indexOf("mPendingLifecycle.add(snapshot)");
    const post = queue.indexOf("mMainHandler.post(mLifecycleDrainRunnable)");
    expect(snapshot).toBeGreaterThan(-1);
    expect(enqueue).toBeGreaterThan(snapshot);
    expect(post).toBeGreaterThan(enqueue);
    expect(queue).not.toContain("dispatchLifecycle(");

    const poll = drain.indexOf("mPendingLifecycle.poll()");
    const dispatch = drain.indexOf("dispatchLifecycle(snapshot)");
    expect(poll).toBeGreaterThan(-1);
    expect(dispatch).toBeGreaterThan(poll);
    expect(lifecycle).toContain("final int transitionId");
    expect(lifecycle).toContain("final IdentitySnapshot startIdentity");
    expect(lifecycle).toContain("final IdentitySnapshot endIdentity");
    expect(lifecycle).toContain(
      'eventData.putInt("transitionId", snapshot.transitionId)',
    );
    expect(lifecycle).toContain(
      'eventData.putMap("startNode", identityData(snapshot.startIdentity))',
    );
    expect(lifecycle).toContain(
      'eventData.putMap("endNode", identityData(snapshot.endIdentity))',
    );
    expect(lifecycle).not.toContain("identityData(mItems");

    // Capture cancellation owns only its named timeout, so queued events from
    // an older session cannot be erased or overtaken by the next commit.
    expect(cancel).toContain(
      "mMainHandler.removeCallbacks(mCaptureTimeoutRunnable)",
    );
    expect(cancel).not.toContain("removeCallbacksAndMessages");
    expect(cancel).not.toContain("mLifecycleDrainRunnable");
    expect(cancel).not.toContain("mPendingLifecycle");

    const releaseCancel = release.indexOf("cancelPendingLifecycle()");
    const releaseRestore = release.indexOf("restoreEndpoints(false)");
    expect(releaseCancel).toBeGreaterThan(-1);
    expect(releaseRestore).toBeGreaterThan(releaseCancel);
    expect(transition.match(/cancelPendingLifecycle\(\)/g)).toHaveLength(2);

    const oldSessionRestore = commit.indexOf("restoreEndpoints(true)");
    const adoptTransition = commit.indexOf("mTransitionId = nextTransitionId");
    expect(oldSessionRestore).toBeGreaterThan(-1);
    expect(adoptTransition).toBeGreaterThan(oldSessionRestore);
    expect(commit).not.toContain("dispatchLifecycle(");
    expect(transition).not.toContain("emitLifecycle(");
    expect(transition.match(/dispatchLifecycle\(/g)).toHaveLength(2);
  });

  it("aligns Android mount retries to one lifecycle-safe UI frame callback", () => {
    const node = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementNode.java",
      "utf8",
    );

    expect(node).toContain("import android.view.Choreographer");
    expect(node).toContain(
      "UiThreadUtil.runOnUiThread(this::scheduleRetryFrame)",
    );
    expect(node).toContain(
      "if (mRetryFrameCallback != null || mRefCount <= 0 || !hasPendingRequests()) return",
    );
    expect(node).toContain("if (mRetryFrameCallback != this) return");
    expect(node).toContain("mRetryFrameCallback = null");
    expect(node).toContain(
      "Choreographer.getInstance().removeFrameCallback(callback)",
    );
    expect(node).toContain("cancelRetryFrameIfIdle()");
    expect(node).toContain("cancelRetryFrame();\n      mView = null");
    expect(node.match(/postFrameCallback\(callback\)/g)).toHaveLength(1);
    expect(node).not.toContain("android.os.Handler");
    expect(node).not.toContain("postDelayed");
    expect(node).not.toContain("RetryRunnable");
  });

  it("keeps the Android source clone visible through late destination capture", () => {
    const transition = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
      "utf8",
    );

    expect(transition).toContain(
      ": startReady || (startItem.getNode() == null && endReady)",
    );
    expect(transition).toContain(
      "mRefreshingRetainedCapture\n            ? isSessionReady()",
    );
    expect(transition).toContain(
      "mSurfaceView.setRendererVisible(mActive && rendererReady)",
    );
    expect(transition).not.toContain("allPresentEndpointsReady");
    expect(transition).toContain(
      "boolean startPresent = startItem.getNode() != null",
    );
    expect(transition).toContain(
      "boolean endPresent = endItem.getNode() != null",
    );
    expect(transition).toContain("(startPresent || endPresent)");
    expect(transition).toContain("(!startPresent || isItemReady(startItem))");
    expect(transition).toContain("(!endPresent || isItemReady(endItem))");
  });

  it("falls back to baked Android snapshots for inseparable clipping and tint", () => {
    const content = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementContent.java",
      "utf8",
    );

    expect(content).toContain("RNSharedElementClipping.hasNonVisibleOverflow(");
    expect(content).toContain("viewGroup.getClipBounds() != null");
    expect(content).toContain("child.getParent() != viewGroup");
    expect(content).toContain("imageView.getColorFilter() != null");
    expect(content).toContain("imageView.getImageTintList() != null");
    expect(content).toContain(
      "imageView.getScaleType() == ImageView.ScaleType.MATRIX",
    );
  });

  it("uses React overflow semantics for Android ancestor clipping", () => {
    const item = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionItem.java",
      "utf8",
    );
    const clipping = readFileSync(
      "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementClipping.java",
      "utf8",
    );

    expect(item).toContain(
      "RNSharedElementClipping.clipsTransitionBounds(viewGroup)",
    );
    expect(clipping).toContain("viewGroup.getClipChildren()");
    expect(clipping).toContain("viewGroup.getClipBounds() != null");
    expect(clipping).toContain("instanceof ReactViewGroup");
    expect(clipping).toContain("getOverflow()");
  });
});
