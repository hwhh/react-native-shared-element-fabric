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
const legacyTransition = readIOS("RNSharedElementTransitionManager.m");

test("node cache identity includes every endpoint dimension", () => {
  for (const field of [
    "_surfaceId",
    "_reactTag",
    "_mountGeneration",
    "_isParent",
    "_ancestorSurfaceId",
    "_ancestorTag",
    "_ancestorGeneration",
  ]) {
    assert.match(key, new RegExp(`${field} == other\\.`));
  }
  assert.match(manager, /NSMutableDictionary<RNSharedElementNodeKey\*, RNSharedElementNode\*>/);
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
  assert.match(host, /if \(didChangeTarget\) \[self rnse_unregister\]/);
  assert.match(registryHeader, /readonly\) RNSharedElementNodeManager \*nodeManager/);
  assert.match(registry, /objc_getAssociatedObject\(window/);
  assert.match(registry, /_nodeManager = \[\[RNSharedElementNodeManager alloc\] init\]/);
  assert.doesNotMatch(registry, /RCTIsReactRootView/);
  assert.doesNotMatch(registry, /surfaceIdForView/);
});

test("Fabric transition preserves composite identity through acquisition", () => {
  assert.match(transition, /registry\.nodeManager/);
  assert.match(transition, /initWithSurfaceId:\(int32_t\)surfaceId/);
  assert.match(transition, /mountGeneration:\(int32_t\)mountGeneration/);
  assert.match(transition, /isParent:isParent/);
  assert.match(transition, /ancestorSurfaceId:\(int32_t\)ancestorSurfaceId/);
  assert.match(transition, /ancestorTag:\(int32_t\)ancestorHandle/);
  assert.match(transition, /ancestorGeneration:\(int32_t\)ancestorMountGeneration/);
  assert.match(transition, /acquireKey:nodeKey view:view/);
  assert.doesNotMatch(transition, /sharedInstance/);
  assert.doesNotMatch(transition, /RCTKeyWindow/);
});

test("unresolved identity replacement detaches stale endpoint and remains retryable", () => {
  assert.match(
    transition,
    /if \(view == nil\)[\s\S]*rnse_assignNode:nil toSlot:slot[\s\S]*rnse_resetAppliedSlot:slot/
  );
  assert.match(transition, /finalizeUpdates:[\s\S]*rnse_applyCurrentProps/);
  assert.match(transition, /didMoveToWindow[\s\S]*rnse_ensureTransition/);
  assert.match(transition, /rnse_teardownTransition[\s\S]*_transition\.startNode = nil/);
});

test("Paper adapter also acquires with generation and ancestor identity", () => {
  assert.match(legacyTransition, /initWithSurfaceId:/);
  assert.match(legacyTransition, /mountGeneration:/);
  assert.match(legacyTransition, /ancestorSurfaceId:/);
  assert.match(legacyTransition, /ancestorGeneration:/);
  assert.match(legacyTransition, /acquireKey:nodeKey view:sourceView/);
});
