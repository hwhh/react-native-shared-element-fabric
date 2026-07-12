import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const readIOS = (name) =>
  readFileSync(new URL(`../../ios/${name}`, import.meta.url), "utf8");

const cornerRadii = readIOS("RNSharedElementCornerRadii.m");
const node = readIOS("RNSharedElementNode.m");
const style = readIOS("RNSharedElementStyle.m");
const transition = readIOS("RNSharedElementTransition.m");
const updateStyle = transition.slice(
  transition.indexOf("- (void) updateStyle"),
  transition.indexOf("- (void) hostBoundsDidChange")
);

test("progress updates reuse one interpolated style and corner-radii object", () => {
  assert.match(transition, /RNSharedElementStyle\* _interpolatedStyle/);
  assert.match(transition, /_interpolatedStyle = \[\[RNSharedElementStyle alloc\] init\]/);
  assert.match(updateStyle, /getInterpolatedStyleInto:_interpolatedStyle/);
  assert.doesNotMatch(updateStyle, /getInterpolatedStyle:startStyle/);
  assert.doesNotMatch(updateStyle, /\[\[RNSharedElementStyle alloc\]/);
});

test("color interpolation preserves endpoint objects when no new color is needed", () => {
  assert.match(style, /if \(position <= 0\.0f\) return color1/);
  assert.match(style, /if \(position >= 1\.0f\) return color2/);
  assert.match(style, /color1 == color2/);
  assert.match(style, /CGColorEqualToColor\(color1\.CGColor, color2\.CGColor\)/);
  assert.match(style, /red1 == red2 && green1 == green2 && blue1 == blue2 && alpha1 == alpha2/);
});

test("corner and ancestor clipping reuse transition-owned mask layers", () => {
  assert.match(transition, /CAShapeLayer\* _outerCornerMaskLayer/);
  assert.match(transition, /CAShapeLayer\* _innerCornerMaskLayer/);
  assert.match(transition, /_clipMaskLayer = \[\[CALayer alloc\] init\]/);
  assert.match(transition, /cornerMaskLayer:\s*_outerCornerMaskLayer/);
  assert.match(transition, /shapeLayer:\s*_innerCornerMaskLayer/);
  assert.match(transition, /@"bounds": \[NSNull null\]/);
  assert.match(transition, /@"path": \[NSNull null\]/);
  assert.match(transition, /@"position": \[NSNull null\]/);
  assert.doesNotMatch(cornerRadii, /\[CAShapeLayer layer\]/);
  assert.doesNotMatch(cornerRadii, /\[\[CAShapeLayer alloc\]/);
});

test("the progress hot path contains no explicit Objective-C allocation", () => {
  assert.ok(updateStyle.length > 0);
  assert.doesNotMatch(updateStyle, /\[\[[^\]]+ alloc\]/);
  assert.doesNotMatch(updateStyle, /\[[A-Za-z][A-Za-z0-9_]* new\]/);
  assert.doesNotMatch(updateStyle, /\[CAShapeLayer layer\]/);
  assert.doesNotMatch(updateStyle, /@\{/);
  assert.doesNotMatch(updateStyle, /\[CATransaction begin\]/);
});

test("composite capture separates child content from interpolated parent chrome", () => {
  assert.match(node, /RNSharedElementCanCaptureChildLayers/);
  assert.match(node, /RNSharedElementRenderChildLayers/);
  assert.match(node, /RNSharedElementLayerToParentTransform/);
  assert.match(node, /view\.layer\.contents != nil/);
  assert.match(node, /\[childLayer renderInContext:context\]/);
  assert.match(node, /CGContextSaveGState\(context\)/);
  assert.match(node, /CGContextRestoreGState\(context\)/);
  assert.match(node, /if \(capturesChildLayers\)/);
  assert.match(node, /includesChrome:!capturesChildLayers/);
  assert.doesNotMatch(node, /layer\.backgroundColor = nil/);
  assert.doesNotMatch(node, /layer\.borderWidth = 0\.0f/);
  assert.doesNotMatch(node, /layer\.shadowOpacity = 0\.0f/);
});
