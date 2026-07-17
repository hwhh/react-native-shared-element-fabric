import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(path, "utf8");
const ios = read("ios/RNSharedElementTransition.m");
const iosComponent = read("ios/RNSharedElementTransitionComponentView.mm");
const iosMath = read("ios/RNSharedElementTransitionMath.h");
const android = read(
  "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransition.java",
);
const androidItem = read(
  "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionItem.java",
);
const web = read("src/web/RNSharedElementTransition.web.ts");

test("MOVE endpoint selection is a total pure policy with one-sided fallback", () => {
  assert.match(iosMath, /RNSharedElementEndpointRequiresContent/);
  assert.match(iosMath, /movePrefersEnd && endConfigured/);
  assert.match(iosMath, /!startConfigured && endConfigured/);
  assert.match(ios, /RNSharedElementEndpointRequiresContent\(/);
  assert.match(android, /endpointRequiresContent\(/);
  assert.match(web, /endpointRequiresContent\(/);
});

test("native request loops skip content for a MOVE geometry-only endpoint", () => {
  const iosRequests = ios.slice(
    ios.indexOf("- (void)requestStylesAndContent"),
    ios.indexOf("- (void)updateViewWithImage"),
  );
  assert.match(
    iosRequests,
    /item\.needsContent && \[self endpointRequiresContentAtIndex:index\]/,
  );

  const androidRequests = android.slice(
    android.indexOf("private void requestStylesAndContent"),
    android.indexOf("private void updateLayout"),
  );
  assert.match(
    androidRequests,
    /item\.getNeedsContent\(\) && endpointRequiresContent\(itemIndex\)/,
  );
});

test("readiness and visibility require content only from the selected pixel owner", () => {
  const iosReady = ios.slice(
    ios.lastIndexOf("- (BOOL)isEndpointReadyAtIndex"),
    ios.indexOf("- (void)resetReadiness"),
  );
  assert.match(
    iosReady,
    /!\[self endpointRequiresContentAtIndex:endpointIndex\] \|\|\s*endpoint\.content != nil/,
  );
  assert.match(ios, /BOOL endpointReady = item == startItem/);

  const androidReady = android.slice(
    android.indexOf("private boolean isItemReady"),
    android.indexOf("private boolean isSessionReady"),
  );
  assert.match(
    androidReady,
    /!endpointRequiresContent\(itemIndex\) \|\| item\.getContent\(\) != null/,
  );
  assert.match(android, /mActive && rendererReady && isItemReady\(item\)/);
});

test("content-policy changes cancel obsolete requests and arm newly-selected captures", () => {
  const iosPolicyChange = ios.slice(
    ios.indexOf("- (void)reconcileContentRequirements"),
    ios.indexOf("- (void)setNodePosition"),
  );
  assert.match(iosPolicyChange, /cancelContentRequestForItemAtIndex/);
  assert.match(iosPolicyChange, /item\.needsContent = YES/);
  assert.match(ios, /setMoveContent[\s\S]*contentPolicyDidChange/);
  assert.match(
    ios,
    /contentPolicyDidChange[\s\S]*reconcileContentRequirements/,
  );

  assert.match(androidItem, /reconcileContentRequirement/);
  assert.match(androidItem, /cancelRequest\(mContentRequest\)/);
  assert.match(androidItem, /mNeedsContent = true/);
  assert.match(android, /setPendingMoveContent/);
  assert.match(android, /setPendingAnimation/);
  assert.match(android, /contentPolicyChanged[\s\S]*reconcileContentRequirements/);
});

test("a retained START-only opening can explicitly prearm a fresh END owner", () => {
  const iosApplyProps = iosComponent.slice(
    iosComponent.indexOf("- (void)rnse_applyProps:"),
    iosComponent.indexOf("- (void)updateProps:"),
  );
  const iosReactivate = ios.slice(
    ios.indexOf("- (void)setActive:"),
    ios.indexOf("- (void) setAnimation:"),
  );
  const iosRefresh = ios.slice(
    ios.lastIndexOf("- (void)prepareRetainedReactivation"),
    ios.lastIndexOf("- (BOOL)isEndpointReadyAtIndex"),
  );

  // iOS installs the END selection while the retained transition is still
  // inactive, then reactivates it. The policy therefore arms a missing END
  // capture before the retained-session refresh/request pass begins.
  assert.ok(
    iosApplyProps.indexOf("setAnimation:(RNSharedElementAnimation)newProps.animation") <
      iosApplyProps.lastIndexOf("_transition.active = newProps.active"),
  );
  assert.match(
    iosReactivate,
    /reuseRetainedCapture[\s\S]*prepareRetainedReactivation[\s\S]*hostDidFinalizeProps/,
  );
  assert.match(
    iosRefresh,
    /_refreshRetainedEnd && \[endItem refreshForRetainedReactivation\]/,
  );

  // Android commits selection and activity atomically: reconcile first arms
  // END, retained reactivation optionally invalidates stale END pixels, and
  // only then does the request loop run.
  const reconcileIndex = android.indexOf(
    "if (nodesChanged || contentPolicyChanged) reconcileContentRequirements();",
  );
  const reactivateIndex = android.indexOf("prepareRetainedReactivation();");
  const requestIndex = android.indexOf("requestStylesAndContent(false);", reactivateIndex);
  assert.ok(reconcileIndex >= 0);
  assert.ok(reactivateIndex > reconcileIndex);
  assert.ok(requestIndex > reactivateIndex);
  assert.match(
    android,
    /mRefreshRetainedEnd[\s\S]*get\(Item\.END\.getValue\(\)\)\.refreshForRetainedReactivation\(\)/,
  );
});

test("fade variants retain full two-endpoint capture semantics", () => {
  assert.match(
    iosMath,
    /if \(!animationIsMove\) return endpointIsEnd \? endConfigured : startConfigured/,
  );
  assert.match(
    android,
    /if \(mAnimation != RNSharedElementAnimation\.MOVE\)[\s\S]*return endpointIsEnd \? endConfigured : startConfigured/,
  );
});

test("historical web fallback receives moveContent and follows the same request policy", () => {
  const webView = read("src/RNSharedElementTransitionView.web.tsx");
  assert.match(web, /public moveContent: RNSharedElementMoveContent/);
  assert.match(web, /item\.needsContent && this\.endpointRequiresContent\(index\)/);
  assert.match(webView, /transition\.moveContent = moveContent/);
});
