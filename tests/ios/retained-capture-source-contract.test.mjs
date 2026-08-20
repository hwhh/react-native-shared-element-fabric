import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) =>
  readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");

const spec = read("src/specs/RNSharedElementTransitionNativeComponent.ts");
const renderer = read("src/internal/SharedElementTransitionRenderer.tsx");
const iosComponent = read("ios/RNSharedElementTransitionComponentView.mm");
const iosTransition = read("ios/RNSharedElementTransition.m");
const iosItem = read("ios/RNSharedElementTransitionItem.m");
const androidManager = read(
  "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionManager.java",
);
const androidTransition = read(
  "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
);
const androidItem = read(
  "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionItem.java",
);

test("retained capture is an additive opt-in Fabric prop on both platforms", () => {
  assert.match(spec, /retainCapture\?: WithDefault<boolean, false>/);
  assert.match(spec, /refreshRetainedEnd\?: WithDefault<boolean, false>/);
  assert.match(spec, /concealStart\?: WithDefault<boolean, true>/);
  assert.match(spec, /concealEnd\?: WithDefault<boolean, true>/);
  assert.match(spec, /moveContent\?: WithDefault<Int32, 0>/);
  assert.match(renderer, /retainCapture = false/);
  assert.match(renderer, /refreshRetainedEnd = false/);
  assert.match(renderer, /concealStart = true/);
  assert.match(renderer, /concealEnd = true/);
  assert.match(renderer, /moveContent = "start"/);
  assert.match(renderer, /retainCapture=\{retainCapture\}/);
  assert.match(renderer, /refreshRetainedEnd=\{refreshRetainedEnd\}/);
  assert.match(renderer, /concealStart=\{concealStart\}/);
  assert.match(renderer, /concealEnd=\{concealEnd\}/);
  assert.match(
    renderer,
    /moveContent=\{nativeMoveContentType\[moveContent\]\}/,
  );
  assert.match(
    iosComponent,
    /_transition\.retainCapture = newProps\.retainCapture/,
  );
  assert.match(
    iosComponent,
    /_transition\.concealStart = newProps\.concealStart/,
  );
  assert.match(
    iosComponent,
    /_transition\.concealEnd = newProps\.concealEnd/,
  );
  assert.match(
    iosComponent,
    /moveContent:\(RNSharedElementMoveContent\)newProps\.moveContent/,
  );
  assert.match(
    androidManager,
    /setRetainCapture[\s\S]*setPendingRetainCapture\(retainCapture\)/,
  );
  assert.match(
    androidManager,
    /setRefreshRetainedEnd[\s\S]*setPendingRefreshRetainedEnd\(refreshRetainedEnd\)/,
  );
  assert.match(
    androidManager,
    /setConcealStart[\s\S]*setPendingConcealStart\(concealStart\)/,
  );
  assert.match(
    androidManager,
    /setConcealEnd[\s\S]*setPendingConcealEnd\(concealEnd\)/,
  );
  assert.match(androidTransition, /boolean mRetainCapture = false/);
  assert.match(androidTransition, /boolean mRefreshRetainedEnd = false/);
  assert.match(androidTransition, /boolean mConcealStart = true/);
  assert.match(androidTransition, /boolean mConcealEnd = true/);
  assert.match(
    androidTransition,
    /RNSharedElementMoveContent mMoveContent = RNSharedElementMoveContent\.START/,
  );
});

test("retained reverse MOVE can fly refreshed END pixels over unchanged geometry", () => {
  assert.match(
    iosTransition,
    /RNSharedElementMoveUsesEndContent[\s\S]*RNSharedElementMoveContentEnd[\s\S]*RNSharedElementEndpointRequiresContent/,
  );
  assert.match(
    iosTransition,
    /contentView1\.frame = moveUsesEndContent[\s\S]*geometryFrame\.endContent[\s\S]*geometryFrame\.startContent/,
  );
  assert.match(
    androidManager,
    /setMoveContent[\s\S]*RNSharedElementMoveContent\.values\(\)/,
  );
  assert.match(
    androidTransition,
    /boolean moveUsesEndContent = moveUsesEndContent\(\)/,
  );
  assert.match(
    androidTransition,
    /renderEnd[\s\S]*RNSharedElementAnimation\.MOVE && moveUsesEndContent/,
  );
  assert.match(
    androidTransition,
    /mEndContentLayout[\s\S]*renderEnd \? endContent : null/,
  );
});

test("an explicitly configured END owner never falls back to START while END is pending", () => {
  const iosMoveSetter = iosTransition.slice(
    iosTransition.indexOf("- (void)setMoveContent:"),
    iosTransition.indexOf("- (void) setResize:"),
  );
  const iosVisibility = iosTransition.slice(
    iosTransition.indexOf("- (void)updateNodeVisibility"),
    iosTransition.lastIndexOf("- (BOOL)isSessionReady"),
  );
  const androidVisibility = androidTransition.slice(
    androidTransition.indexOf("private void updateNodeVisibility()"),
    androidTransition.indexOf("private boolean isItemReady"),
  );

  assert.match(iosMoveSetter, /\[self contentPolicyDidChange\]/);
  assert.match(
    iosVisibility,
    /endpointRequiresContentAtIndex:ITEM_START[\s\S]*startReady[\s\S]*endpointRequiresContentAtIndex:ITEM_END[\s\S]*endReady[\s\S]*rendererReady = rendererReady && selectedContentReady/,
  );
  assert.match(androidTransition, /setPendingMoveContent/);
  assert.match(
    androidVisibility,
    /endpointRequiresContent\(Item\.START\.getValue\(\)\)[\s\S]*startReady[\s\S]*endpointRequiresContent\(Item\.END\.getValue\(\)\)[\s\S]*endReady[\s\S]*rendererReady = rendererReady && selectedContentReady/,
  );
});

test("iOS recalculates ancestor compensation for replacement and retained sessions", () => {
  const transitionSetter = iosTransition.slice(
    iosTransition.indexOf("- (void)setTransitionId:"),
    iosTransition.indexOf("- (void)setRetainCapture:"),
  );
  const activeSetter = iosTransition.slice(
    iosTransition.indexOf("- (void)setActive:"),
    iosTransition.indexOf("- (void) setAnimation:"),
  );

  assert.match(transitionSetter, /_initialVisibleAncestorIndex = -1/);
  assert.match(activeSetter, /_initialVisibleAncestorIndex = -1/);
  assert.ok(
    activeSetter.indexOf("_initialVisibleAncestorIndex = -1") <
      activeSetter.indexOf("[self prepareRetainedReactivation]"),
  );
});

test("endpoint conceal policies change only their visibility ownership", () => {
  const iosSetter = iosTransition.slice(
    iosTransition.indexOf("- (void)setConcealStart:"),
    iosTransition.indexOf("- (void)setActive:"),
  );
  const iosVisibility = iosTransition.slice(
    iosTransition.indexOf("- (void)updateNodeVisibility"),
    iosTransition.lastIndexOf("- (BOOL)isSessionReady"),
  );
  const androidVisibility = androidTransition.slice(
    androidTransition.indexOf("private void updateNodeVisibility()"),
    androidTransition.indexOf("private boolean isItemReady"),
  );

  assert.match(iosSetter, /_concealStart = concealStart/);
  assert.match(iosSetter, /_concealEnd = concealEnd/);
  assert.match(iosSetter, /\[self updateNodeVisibility\]/);
  assert.doesNotMatch(iosSetter, /restartSession|requestStylesAndContent/);
  assert.match(
    iosVisibility,
    /item == startItem && !_concealStart[\s\S]*hidden = NO/,
  );
  assert.match(
    iosVisibility,
    /item == endItem && !_concealEnd[\s\S]*hidden = NO/,
  );
  assert.match(
    androidVisibility,
    /item == startItem && !mConcealStart[\s\S]*hidden = false/,
  );
  assert.match(
    androidVisibility,
    /item == endItem && !mConcealEnd[\s\S]*hidden = false/,
  );
  assert.doesNotMatch(
    androidVisibility,
    /restartSession|requestStylesAndContent/,
  );
});

test("dormancy retains only a fully-ready, non-failed capture", () => {
  const iosDeactivate = iosTransition.slice(
    iosTransition.indexOf("- (void)setActive:"),
    iosTransition.indexOf("- (void) setAnimation:"),
  );
  assert.match(
    iosDeactivate,
    /BOOL canRetain = _retainCapture &&\s*!_captureFailureEmitted &&\s*\[self isSessionReady\]/,
  );
  assert.match(
    iosDeactivate,
    /\[self restoreEndpoints\][\s\S]*if \(canRetain\)[\s\S]*_captureRetained = YES/,
  );
  assert.match(
    iosDeactivate,
    /else \{\s*\[self discardCapturedSession\];\s*\}/,
  );

  const androidInactive = androidTransition.slice(
    androidTransition.indexOf("if (!mActive)"),
    androidTransition.indexOf("if (resumeRetainedCapture)"),
  );
  assert.match(
    androidInactive,
    /boolean canRetain = activityChanged[\s\S]*mRetainCapture[\s\S]*!mCaptureFailureLatched[\s\S]*isSessionReady\(\)/,
  );
  assert.match(
    androidInactive,
    /if \(canRetain\)[\s\S]*mCaptureRetained = true[\s\S]*else if[\s\S]*discardCapturedSession\(\)/,
  );
});

test("same-identity reactivation pins START and optionally refreshes attached END", () => {
  assert.match(
    iosTransition,
    /BOOL reuseRetainedCapture = _retainCapture && _captureRetained/,
  );
  assert.match(
    iosItem,
    /refreshForRetainedReactivation[\s\S]*!\[_node isSourceAttached\][\s\S]*\[self beginRetainedRefresh\]/,
  );
  assert.doesNotMatch(
    iosItem.slice(iosItem.indexOf("- (BOOL)refreshForRetainedReactivation")),
    /\[self restartSession\]/,
  );
  const iosResume = iosTransition.slice(
    iosTransition.lastIndexOf("- (void)prepareRetainedReactivation"),
    iosTransition.lastIndexOf("- (BOOL)isEndpointReadyAtIndex"),
  );
  assert.match(
    iosResume,
    /_refreshRetainedEnd && \[endItem refreshForRetainedReactivation\]/,
  );
  assert.doesNotMatch(iosResume, /ITEM_START/);
  assert.match(
    iosTransition,
    /_refreshingRetainedCapture\s*\? \[self isSessionReady\]/,
  );

  assert.match(
    androidTransition,
    /boolean resumeRetainedCapture =[\s\S]*!transitionChanged[\s\S]*!nodesChanged[\s\S]*mRetainCapture[\s\S]*wasCaptureRetained/,
  );
  assert.match(
    androidItem,
    /refreshForRetainedReactivation[\s\S]*!mNode\.isSourceAttached\(\)[\s\S]*restartSession\(\)/,
  );
  const androidResume = androidTransition.slice(
    androidTransition.indexOf("private void prepareRetainedReactivation()"),
    androidTransition.indexOf("private void updateCaptureDeadlines()"),
  );
  assert.match(androidResume, /mRefreshRetainedEnd/);
  assert.match(androidResume, /Item\.END\.getValue\(\)/);
  assert.doesNotMatch(androidResume, /Item\.START\.getValue\(\)/);
  assert.match(
    androidTransition,
    /mRefreshingRetainedCapture\s*\? isSessionReady\(\)/,
  );
});

test("retained sessions reset readiness and release on invalidation", () => {
  const iosActivate = iosTransition.slice(
    iosTransition.indexOf("- (void)setActive:"),
    iosTransition.indexOf("- (void) setAnimation:"),
  );
  assert.ok(
    iosActivate.indexOf("[self resetReadiness]") <
      iosActivate.indexOf("[self prepareRetainedReactivation]"),
  );
  assert.match(
    iosTransition,
    /previousNode != node && \(_captureRetained \|\| _refreshingRetainedCapture\)[\s\S]*discardCapturedSession/,
  );
  assert.match(
    iosTransition,
    /if \(!retainCapture && !_active\) \[self discardCapturedSession\]/,
  );

  assert.ok(
    androidTransition.indexOf("resetReadiness();") <
      androidTransition.indexOf("prepareRetainedReactivation();"),
  );
  assert.match(
    androidTransition,
    /retainedIdentityChanged[\s\S]*discardCapturedSession\(\)/,
  );
  assert.match(
    androidTransition,
    /failCapture[\s\S]*restoreEndpoints\(true\);\s*discardCapturedSession\(\)/,
  );
});
