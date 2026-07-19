import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const transition = readFileSync(
  new URL("../../ios/RNSharedElementTransition.m", import.meta.url),
  "utf8",
);
const item = readFileSync(
  new URL("../../ios/RNSharedElementTransitionItem.m", import.meta.url),
  "utf8",
);
const node = readFileSync(
  new URL("../../ios/RNSharedElementNode.m", import.meta.url),
  "utf8",
);
const content = readFileSync(
  new URL("../../ios/RNSharedElementContent.m", import.meta.url),
  "utf8",
);
const geometry = readFileSync(
  new URL("../../ios/RNSharedElementTransitionGeometry.h", import.meta.url),
  "utf8",
);

test("node position is sanitized once at the engine boundary", () => {
  assert.match(
    transition,
    /RNSharedElementSanitizeNodePosition\(\(double\)nodePosition\)/,
  );
  assert.doesNotMatch(transition, /MIN\(MAX\(_nodePosition/);
});

test("MOVE defaults to START pixels and can explicitly render END for reverse motion", () => {
  assert.match(transition, /RNSharedElementMoveUsesEndContent\(/);
  assert.match(
    transition,
    /RNSharedElementEndpointRequiresContent\([\s\S]*moveContent == RNSharedElementMoveContentEnd/,
  );
  assert.match(transition, /moveUsesEndContent \? endContent : startContent/);
  assert.match(
    transition,
    /if \(_animation != RNSharedElementAnimationMove &&/,
  );
  assert.match(
    transition,
    /contentView1\.frame = moveUsesEndContent[\s\S]*geometryFrame\.endContent[\s\S]*geometryFrame\.startContent/,
  );
  assert.doesNotMatch(
    transition,
    /newArea|currentArea|higher-resolution content flies/,
  );
  assert.doesNotMatch(
    node,
    /higher-resolution of start\/end|hero render flies/,
  );
});

test("one pure geometry policy drives every animation's resize and alignment", () => {
  assert.match(transition, /RNSharedElementGeometryEvaluate\(/);
  assert.match(transition, /geometryFrame\.startContent/);
  assert.match(transition, /geometryFrame\.endContent/);
  assert.doesNotMatch(transition, /switch \(_resize\)/);
  assert.doesNotMatch(transition, /switch \(_align\)/);
  assert.match(geometry, /RNSharedElementGeometryResizeStretch/);
  assert.match(geometry, /RNSharedElementGeometryResizeClip/);
  assert.match(geometry, /RNSharedElementGeometryResizeNone/);
  assert.match(geometry, /RNSharedElementGeometryAlignCenterBottom/);
});

test("endpoint changes clear renderer and item lifecycle state", () => {
  assert.match(
    transition,
    /for \(UIView\* contentView in \[_innerClipView\.subviews copy\]\)/,
  );
  assert.match(transition, /updateViewWithImage:_primaryImageView image:nil/);
  assert.match(transition, /_initialVisibleAncestorIndex = -1/);
  assert.match(item, /_hasCalledOnMeasure = NO/);
  assert.match(item, /_visibleLayoutCache = CGRectNull/);
});

test("restoration reveals endpoints before removing the clone and acknowledging completion", () => {
  const restoration = transition.slice(
    transition.indexOf("- (void)restoreEndpoints"),
    transition.indexOf("- (void) hostDidFinalizeProps"),
  );
  const revealEndpoints = restoration.indexOf("item.hidden = NO");
  const hideClone = restoration.indexOf("_outerStyleView.hidden = YES");
  const acknowledge = restoration.indexOf('_onLifecycle(@"restored", @"")');

  assert.ok(revealEndpoints >= 0);
  assert.ok(hideClone > revealEndpoints);
  assert.ok(acknowledge > hideClone);
});

test("endpoint measurements wait for content readiness", () => {
  assert.match(
    transition,
    /startItem\.style != nil\) && \(startItem\.content != nil\)/,
  );
  assert.match(
    transition,
    /endItem\.style != nil\) && \(endItem\.content != nil\)/,
  );
});

test("endpoint readiness includes its configured ancestor everywhere it is consumed", () => {
  const visibility = transition.slice(
    transition.indexOf("- (void)updateNodeVisibility"),
    transition.indexOf("- (void)resetReadiness"),
  );
  const lifecycle = transition.slice(
    transition.lastIndexOf("- (void)updateLifecycle"),
    transition.lastIndexOf("- (void)cancelPendingRequests"),
  );
  const deadline = transition.slice(
    transition.lastIndexOf("- (void)updateCaptureDeadlines"),
    transition.lastIndexOf("- (void)restoreEndpoints"),
  );
  const assertEndpointChecks = (source) => {
    const hasExplicitChecks =
      /isEndpointReadyAtIndex:ITEM_START\s+ancestorIndex:ITEM_START_ANCESTOR/.test(
        source,
      ) &&
      /isEndpointReadyAtIndex:ITEM_END\s+ancestorIndex:ITEM_END_ANCESTOR/.test(
        source,
      );
    const hasIndexedChecks =
      /endpointIndexes\[\] = \{ ITEM_START, ITEM_END \}/.test(source) &&
      /ancestorIndexes\[\] = \{ ITEM_START_ANCESTOR, ITEM_END_ANCESTOR \}/.test(
        source,
      ) &&
      /isEndpointReadyAtIndex:itemIndex\s+ancestorIndex:ancestorIndexes\[endpoint\]/.test(
        source,
      );
    assert.ok(hasExplicitChecks || hasIndexedChecks);
  };

  assert.match(
    transition,
    /!\[self endpointRequiresContentAtIndex:endpointIndex\] \|\|\s*endpoint\.content != nil\) &&\s*\(ancestor\.node == nil \|\| ancestor\.style != nil\)/,
  );
  assertEndpointChecks(visibility);
  assertEndpointChecks(lifecycle);
  assertEndpointChecks(deadline);
  assert.doesNotMatch(transition, /isItemReady:/);
});

test("aggregate readiness accepts one-sided transitions without false endpoint events", () => {
  const lifecycle = transition.slice(
    transition.lastIndexOf("- (void)updateLifecycle"),
    transition.lastIndexOf("- (void)cancelPendingRequests"),
  );

  assert.match(
    lifecycle,
    /BOOL endpointsReady = \(startPresent \|\| endPresent\) &&\s*\(!startPresent \|\| startReady\) &&\s*\(!endPresent \|\| endReady\)/,
  );
  assert.match(lifecycle, /if \(startReady && !_startReadyEmitted\)/);
  assert.match(lifecycle, /if \(endReady && !_endReadyEmitted\)/);
  assert.match(lifecycle, /if \(endpointsReady && !_readyEmitted\)/);
});

test("configured but unresolved endpoints remain pending instead of becoming absent", () => {
  const visibility = transition.slice(
    transition.indexOf("- (void)updateNodeVisibility"),
    transition.indexOf("- (void)resetReadiness"),
  );
  const lifecycle = transition.slice(
    transition.lastIndexOf("- (void)updateLifecycle"),
    transition.lastIndexOf("- (void)cancelRequestsForItemAtIndex"),
  );
  const deadlines = transition.slice(
    transition.lastIndexOf("- (void)updateCaptureDeadlines"),
    transition.lastIndexOf("- (void)restoreEndpoints"),
  );

  assert.match(visibility, /!_startNodeConfigured && endReady/);
  assert.match(lifecycle, /BOOL startPresent = _startNodeConfigured/);
  assert.match(lifecycle, /BOOL endPresent = _endNodeConfigured/);
  assert.match(transition, /return configured &&\s*endpoint\.node != nil/);
  assert.match(
    deadlines,
    /const BOOL configured\[\] = \{ _startNodeConfigured, _endNodeConfigured \}/,
  );
});

test("capture requests are owned and cancelled by an exact endpoint slot", () => {
  assert.match(node, /@implementation RNSharedElementNodeRequest/);
  assert.match(node, /request\.token = token/);
  assert.match(node, /removeObjectIdenticalTo:request/);
  assert.match(node, /!request\.isCancelled/);
  assert.match(transition, /RNSharedElementNodeRequest\* _styleRequests\[4\]/);
  assert.match(
    transition,
    /RNSharedElementNodeRequest\* _contentRequests\[4\]/,
  );
  assert.match(transition, /requestStyle:self token:item/);
  assert.match(transition, /requestContent:self token:item/);
  assert.match(
    transition,
    /RNSharedElementTransitionItem\* item = request\.token/,
  );
  assert.match(
    transition,
    /pendingRequest != nil && pendingRequest != request/,
  );
  assert.doesNotMatch(node, /removeObject:delegate/);
  assert.doesNotMatch(transition, /cancelRequests:self/);
});

test("each endpoint replacement receives its own absolute capture deadline", () => {
  const deadlines = transition.slice(
    transition.lastIndexOf("- (void)updateCaptureDeadlines"),
    transition.lastIndexOf("- (void)restoreEndpoints"),
  );

  assert.match(transition, /NSTimeInterval _captureDeadlines\[4\]/);
  assert.match(transition, /_captureDeadlines\[index\] = 0/);
  assert.match(
    deadlines,
    /_captureDeadlines\[itemIndex\] = now \+ RNSE_CAPTURE_TIMEOUT_SECONDS/,
  );
  assert.match(deadlines, /earliestDeadline = MIN\(earliestDeadline/);
  assert.match(deadlines, /\[strongSelf updateCaptureDeadlines\]/);
  assert.doesNotMatch(transition, /start-and-end-capture-timeout/);
});

test("fade-in and fade-out apply progress to the shadow plane", () => {
  assert.match(transition, /RNSharedElementAnimationFadeIn\) return position/);
  assert.match(
    transition,
    /RNSharedElementAnimationFadeOut\) return 1\.0f - position/,
  );
  assert.match(transition, /style\.shadowOpacity \* style\.opacity \* opacity/);
  assert.match(
    transition,
    /opacity:RNSharedElementShadowPlaneOpacity\(\s*_animation,\s*_nodePosition/,
  );
});

test("fade composition separates chrome and honors raster alpha", () => {
  assert.match(transition, /UIView\* _chromeStyleView/);
  assert.match(transition, /UIView\* _borderStyleView/);
  assert.ok(
    transition.indexOf("addSubview:_chromeStyleView") <
      transition.indexOf("addSubview:_innerClipView"),
  );
  assert.ok(
    transition.indexOf("addSubview:_innerClipView") <
      transition.indexOf("addSubview:_borderStyleView"),
  );
  assert.match(transition, /applyShadowStyle:interpolatedStyle/);
  assert.match(transition, /startIncludesChrome/);
  assert.match(transition, /endIncludesChrome/);
  assert.match(transition, /RNSharedElementGeometryCanKeepBottomOpaque\(/);
  assert.match(geometry, /RNSharedElementGeometryRectsHaveSameCoverage/);
  assert.match(content, /CGImageGetAlphaInfo/);
  assert.match(content, /kCGImageAlphaNoneSkipFirst/);
  assert.match(node, /RNSharedElementHasOpaqueFill/);
  assert.match(node, /opaque:!capturesChildLayers/);
  assert.doesNotMatch(
    transition,
    /startItem\.content && startItem\.content\.type == RNSharedElementContentTypeRawImage/,
  );
});

test("zero-bounds content remains on the bounded retry loop", () => {
  assert.match(
    node,
    /if \(!bounds\.size\.width \|\| !bounds\.size\.height\) \{[\s\S]*return \[self updateRetryLoop\]/,
  );
  assert.match(
    node,
    /_displayLink = \[CADisplayLink displayLinkWithTarget:self/,
  );
  assert.match(node, /forMode:NSRunLoopCommonModes/);
  assert.doesNotMatch(node, /forMode:NSDefaultRunLoopMode/);
});

test("raw UIImage capture is reserved for visually equivalent bitmap hosts", () => {
  assert.match(node, /RNSharedElementCanUseRawImage/);
  assert.match(node, /UIImageRenderingModeAlwaysTemplate/);
  assert.match(node, /image\.isSymbolImage/);
  assert.match(node, /imageView\.highlighted/);
  assert.match(node, /imageView\.isAnimating/);
  assert.match(node, /imageView\.animationImages\.count > 0/);
  assert.match(node, /styleConfig\[@"resizeMode"\].*isEqual:@"repeat"/);
  assert.match(node, /layer\.compositingFilter != nil/);
  assert.match(node, /layer\.filters\.count > 0/);
  assert.match(node, /layer\.backgroundFilters\.count > 0/);
  assert.match(node, /RNSharedElementNestedImageViewIsNeutral/);
  assert.match(
    node,
    /hasUnrepresentedClip[\s\S]*!\[view isKindOfClass:\[UIImageView class\]\]/,
  );
  assert.match(
    node,
    /isKindOfImageView:contentView\] &&\s*RNSharedElementCanUseRawImage/,
  );
  assert.match(node, /type:RNSharedElementContentTypeRawImage/);
  assert.match(node, /type:RNSharedElementContentTypeSnapshotImage/);
});

test("full-layer capture leaves endpoint opacity for the transition surface", () => {
  assert.match(node, /RNSharedElementRenderLayerWithoutRootOpacity/);
  assert.match(node, /float rootOpacity = layer\.opacity/);
  assert.match(node, /\[CATransaction setDisableActions:YES\]/);
  assert.match(node, /@finally \{/);
  assert.match(node, /layer\.opacity = rootOpacity/);
});
