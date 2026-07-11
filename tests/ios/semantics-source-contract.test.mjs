import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const transition = readFileSync(
  new URL("../../ios/RNSharedElementTransition.m", import.meta.url),
  "utf8"
);
const item = readFileSync(
  new URL("../../ios/RNSharedElementTransitionItem.m", import.meta.url),
  "utf8"
);
const node = readFileSync(
  new URL("../../ios/RNSharedElementNode.m", import.meta.url),
  "utf8"
);

test("node position is sanitized once at the engine boundary", () => {
  assert.match(
    transition,
    /RNSharedElementSanitizeNodePosition\(\(double\)nodePosition\)/
  );
  assert.doesNotMatch(transition, /MIN\(MAX\(_nodePosition/);
});

test("MOVE binds only semantic START raster content", () => {
  assert.match(
    transition,
    /startContent\.data\];\n\s*}\n\n\s*\/\/ MOVE has semantic identity/
  );
  assert.match(
    transition,
    /if \(_animation != RNSharedElementAnimationMove &&/
  );
  assert.doesNotMatch(transition, /newArea|currentArea|higher-resolution content flies/);
  assert.doesNotMatch(node, /higher-resolution of start\/end|hero render flies/);
});

test("endpoint changes clear renderer and item lifecycle state", () => {
  assert.match(transition, /for \(UIView\* contentView in \[_innerClipView\.subviews copy\]\)/);
  assert.match(transition, /updateViewWithImage:_primaryImageView image:nil/);
  assert.match(transition, /_initialVisibleAncestorIndex = -1/);
  assert.match(item, /_hasCalledOnMeasure = NO/);
  assert.match(item, /_visibleLayoutCache = CGRectNull/);
});

test("endpoint measurements wait for content readiness", () => {
  assert.match(
    transition,
    /startItem\.style != nil\) && \(startItem\.content != nil\)/
  );
  assert.match(
    transition,
    /endItem\.style != nil\) && \(endItem\.content != nil\)/
  );
});
