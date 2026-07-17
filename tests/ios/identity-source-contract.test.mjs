import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const readIOS = (name) =>
  readFileSync(new URL(`../../ios/${name}`, import.meta.url), "utf8");

const host = readIOS("RNSharedElementHostComponentView.mm");
const key = readIOS("RNSharedElementNodeKey.m");
const manager = readIOS("RNSharedElementNodeManager.m");
const node = readIOS("RNSharedElementNode.m");
const registryHeader = readIOS("RNSharedElementRegistry.h");
const registry = readIOS("RNSharedElementRegistry.m");
const transition = readIOS("RNSharedElementTransitionComponentView.mm");
const hostDidMoveToWindow = host.slice(
  host.indexOf("- (void)didMoveToWindow"),
  host.indexOf("- (void)updateEventEmitter"),
);

test("node cache identity includes every endpoint dimension", () => {
  for (const field of [
    "_surfaceId",
    "_reactTag",
    "_mountGeneration",
    "_isParent",
    "_captureMode",
    "_ancestorSurfaceId",
    "_ancestorTag",
    "_ancestorGeneration",
  ]) {
    assert.match(key, new RegExp(`${field} == other\\.`));
  }
  assert.match(
    manager,
    /NSMutableDictionary<RNSharedElementNodeKey\*, RNSharedElementNode\*>/,
  );
  assert.match(manager, /objectForKey:nodeKey/);
  assert.match(manager, /objectForKey:node\.nodeKey/);
  assert.match(manager, /removeObjectForKey:node\.nodeKey/);
  assert.doesNotMatch(manager, /sharedInstance/);
  assert.doesNotMatch(manager, /objectForKey:reactTag/);
  assert.match(node, /_reactTag = @\(nodeKey\.reactTag\)/);
  assert.match(node, /_isParent = nodeKey\.isParent/);
});

test("Fabric registration uses exact surface and window-scoped ownership", () => {
  assert.match(host, /getEventTarget\(\)/);
  assert.match(host, /eventTarget->getSurfaceId\(\)/);
  assert.match(
    host,
    /if \(didChangeTarget\) _didEmitRegistration = NO;/,
  );
  assert.match(
    host,
    /if \(self\.window == nil\)[\s\S]*rnse_emitUnavailableIfPossible[\s\S]*return;/,
  );
  assert.match(
    host,
    /_registry == registry[\s\S]*_registeredSurfaceId == surfaceId[\s\S]*_registeredTag == tag\) return;/,
  );
  assert.doesNotMatch(hostDidMoveToWindow, /rnse_clearVisibilityLeases/);
  assert.doesNotMatch(hostDidMoveToWindow, /rnse_unregister/);
  assert.match(
    registryHeader,
    /readonly\) RNSharedElementNodeManager \*nodeManager/,
  );
  assert.match(registry, /objc_getAssociatedObject\(window/);
  assert.match(
    registry,
    /_nodeManager = \[\[RNSharedElementNodeManager alloc\] init\]/,
  );
  assert.doesNotMatch(registry, /RCTIsReactRootView/);
  assert.doesNotMatch(registry, /surfaceIdForView/);
});

test("Fabric visibility leases zero composited opacity and preserve declarative opacity", () => {
  assert.match(host, /CGFloat _requestedOpacity;/);
  assert.match(
    host,
    /_requestedOpacity = \(CGFloat\)newViewProps\.opacity;/,
  );
  assert.match(
    host,
    /RNSharedElementSetOpacityWithoutActions\(self\.layer, 0\.0f\);/,
  );
  assert.match(
    host,
    /RNSharedElementSetOpacityWithoutActions\(self\.layer, _requestedOpacity\);/,
  );
  assert.match(host, /\[CATransaction setDisableActions:YES\];/);
  assert.match(host, /\[super setHidden:YES\];/);
  assert.match(node, /_leasedViewOpacity = visibilityView\.layer\.opacity;/);
  assert.match(node, /visibilityView\.layer\.opacity = 0\.0f;/);
  assert.match(node, /view == _leasedView/);
  assert.match(node, /rnse_requestedOpacity/);
});

test("Fabric transition preserves composite identity through acquisition", () => {
  assert.match(transition, /registry\.nodeManager/);
  assert.match(transition, /initWithSurfaceId:\(int32_t\)surfaceId/);
  assert.match(transition, /mountGeneration:\(int32_t\)mountGeneration/);
  assert.match(transition, /isParent:isParent/);
  assert.match(
    transition,
    /captureMode:\(RNSharedElementCaptureMode\)captureMode/,
  );
  assert.match(transition, /ancestorSurfaceId:\(int32_t\)ancestorSurfaceId/);
  assert.match(transition, /ancestorTag:\(int32_t\)ancestorHandle/);
  assert.match(
    transition,
    /ancestorGeneration:\(int32_t\)ancestorMountGeneration/,
  );
  assert.match(
    transition,
    /acquireKey:nodeKey[\s\S]*view:view[\s\S]*styleConfig:styleConfig/,
  );
  assert.doesNotMatch(transition, /sharedInstance/);
  assert.doesNotMatch(transition, /RCTKeyWindow/);
});

test("declarative endpoint style participates in applied-slot identity", () => {
  const equalityCheck = transition.indexOf(
    "nodeStyle == _appliedNodeStyle[slot]",
  );
  const parse = transition.indexOf("RNSEStyleConfigFromJSON(nodeStyle)");

  assert.ok(equalityCheck >= 0);
  assert.ok(parse > equalityCheck);
  assert.match(transition, /_appliedNodeStyle\[slot\] = nodeStyle/);
  assert.match(manager, /\[node updateStyleConfig:styleConfig\]/);
  assert.match(node, /_styleConfig = \[styleConfig copy\]/);
});

test("unresolved identity replacement detaches stale endpoint and remains retryable", () => {
  assert.match(
    transition,
    /if \(view == nil\)[\s\S]*rnse_assignNode:nil toSlot:slot[\s\S]*rnse_resetAppliedSlot:slot/,
  );
  assert.match(transition, /finalizeUpdates:[\s\S]*rnse_applyCurrentProps/);
  assert.match(transition, /didMoveToWindow[\s\S]*rnse_ensureTransition/);
  assert.match(
    transition,
    /rnse_teardownTransition[\s\S]*_transition\.startNode = nil/,
  );
});

test("Fabric transition retains its registry and engine across transient window detach", () => {
  const ensureTransition = transition.slice(
    transition.indexOf("- (void)rnse_ensureTransition"),
    transition.indexOf("#pragma mark - React-tag resolution"),
  );

  assert.match(transition, /RNSharedElementRegistry\* _registry;/);
  assert.doesNotMatch(transition, /__weak RNSharedElementRegistry\* _registry/);
  assert.match(ensureTransition, /if \(self\.window == nil\) return;/);
  assert.doesNotMatch(ensureTransition, /self\.window == nil\s*\?\s*nil/);
  assert.match(
    ensureTransition,
    /if \(_registry != registry\) \{[\s\S]*rnse_teardownTransition[\s\S]*_registry = registry/,
  );
});

test("ending props restore the old active identity before applying new slots", () => {
  const applyProps = transition.slice(
    transition.indexOf("- (void)rnse_applyProps:"),
    transition.indexOf("- (void)updateProps:"),
  );
  const deactivate = applyProps.indexOf("if (shouldDeactivate) _transition.active = NO");
  const replaceSession = applyProps.indexOf("_transition.transitionId =");
  const applyFirstSlot = applyProps.indexOf("[self rnse_applySlot:");

  assert.match(
    applyProps,
    /_transition\.isActive && \(sessionChanged \|\| !newProps\.active\)/,
  );
  assert.ok(deactivate >= 0);
  assert.ok(replaceSession > deactivate);
  assert.ok(applyFirstSlot > replaceSession);
});

test("configured endpoint identity is published before native slot resolution", () => {
  const applyProps = transition.slice(
    transition.indexOf("- (void)rnse_applyProps:"),
    transition.indexOf("- (void)updateProps:"),
  );
  const configure = applyProps.indexOf("setStartNodeConfigured:");
  const applyFirstSlot = applyProps.indexOf("[self rnse_applySlot:");

  assert.ok(configure >= 0);
  assert.ok(applyFirstSlot > configure);
  assert.match(
    applyProps,
    /setStartNodeConfigured:newProps\.startNode\.node\.nodeHandle > 0\s+endNodeConfigured:newProps\.endNode\.node\.nodeHandle > 0/,
  );
});

test("nodeFromRef compatibility is isolated from exact Fabric endpoints", () => {
  assert.match(transition, /Compatibility fallback for public nodeFromRef/);
  assert.match(transition, /if \(mountGeneration > 0\)/);
  assert.match(
    transition,
    /resolveSurfaceId:surfaceId tag:handle generation:mountGeneration/,
  );
  assert.match(transition, /rnse_resolveViewForTag:handle/);
});
