import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const readIOS = (name) =>
  readFileSync(new URL(`../../ios/${name}`, import.meta.url), "utf8");

const cornerRadii = readIOS("RNSharedElementCornerRadii.m");
const node = readIOS("RNSharedElementNode.m");
const style = readIOS("RNSharedElementStyle.m");
const transition = readIOS("RNSharedElementTransition.m");
const component = readIOS("RNSharedElementTransitionComponentView.mm");
const updateStyle = transition.slice(
  transition.indexOf("- (void) updateStyle"),
  transition.indexOf("- (void) hostBoundsDidChange"),
);

test("progress updates reuse one interpolated style and corner-radii object", () => {
  assert.match(transition, /RNSharedElementStyle\* _interpolatedStyle/);
  assert.match(
    transition,
    /_interpolatedStyle = \[\[RNSharedElementStyle alloc\] init\]/,
  );
  assert.match(updateStyle, /getInterpolatedStyleInto:_interpolatedStyle/);
  assert.doesNotMatch(updateStyle, /getInterpolatedStyle:startStyle/);
  assert.doesNotMatch(updateStyle, /\[\[RNSharedElementStyle alloc\]/);
});

test("color interpolation preserves endpoint objects when no new color is needed", () => {
  assert.match(style, /if \(position <= 0\.0f\) return color1/);
  assert.match(style, /if \(position >= 1\.0f\) return color2/);
  assert.match(style, /color1 == color2/);
  assert.match(
    style,
    /CGColorEqualToColor\(color1\.CGColor, color2\.CGColor\)/,
  );
  assert.match(
    style,
    /red1 == red2 && green1 == green2 && blue1 == blue2 && alpha1 == alpha2/,
  );
});

test("corner and ancestor clipping reuse transition-owned mask layers", () => {
  assert.match(transition, /CAShapeLayer\* _outerCornerMaskLayer/);
  assert.match(transition, /CAShapeLayer\* _innerCornerMaskLayer/);
  assert.match(transition, /CAShapeLayer\* _borderStrokeLayer/);
  assert.match(transition, /_clipMaskLayer = \[\[CALayer alloc\] init\]/);
  assert.match(transition, /backgroundMaskLayer:\s*_outerCornerMaskLayer/);
  assert.match(transition, /borderStrokeLayer:\s*_borderStrokeLayer/);
  assert.match(transition, /shapeLayer:\s*_innerCornerMaskLayer/);
  assert.match(transition, /@"bounds": \[NSNull null\]/);
  assert.match(transition, /@"path": \[NSNull null\]/);
  assert.match(transition, /@"position": \[NSNull null\]/);
  assert.doesNotMatch(cornerRadii, /\[CAShapeLayer layer\]/);
  assert.doesNotMatch(cornerRadii, /\[\[CAShapeLayer alloc\]/);
});

test("the foreground border is one stable exact rounded-path stroke", () => {
  assert.match(
    transition,
    /_borderStrokeLayer = \[\[CAShapeLayer alloc\] init\]/,
  );
  assert.match(
    transition,
    /\[_borderStyleView\.layer addSublayer:_borderStrokeLayer\]/,
  );
  assert.match(transition, /borderLayer\.borderWidth = 0\.0f/);
  assert.match(transition, /borderLayer\.mask = nil/);
  assert.doesNotMatch(transition, /_borderCornerMaskLayer|borderMaskLayer/);
  assert.match(cornerRadii, /updateBorderStrokeForLayer/);
  assert.match(cornerRadii, /CGFloat halfWidth = effectiveWidth \/ 2\.0f/);
  assert.match(cornerRadii, /RCTGetCornerInsets\([\s\S]*strokeInsets/);
  assert.match(cornerRadii, /RCTPathCreateWithRoundedRect\(/);
  assert.match(cornerRadii, /shapeLayer\.path = path/);
  assert.match(cornerRadii, /RNSharedElementDottedPattern = @\[@0, @2\]/);
  assert.match(cornerRadii, /RNSharedElementDashedPattern = @\[@3, @3\]/);
  assert.match(
    cornerRadii,
    /lineDashPattern isEqualToArray:RNSharedElementDottedPattern/,
  );
  assert.match(
    cornerRadii,
    /lineDashPattern isEqualToArray:RNSharedElementDashedPattern/,
  );
  assert.match(
    cornerRadii,
    /shapeLayer\.lineDashPattern = RNSharedElementDottedPattern/,
  );
  assert.match(
    cornerRadii,
    /shapeLayer\.lineDashPattern = RNSharedElementDashedPattern/,
  );
  assert.match(cornerRadii, /shapeLayer\.lineCap = kCALineCapRound/);
});

test("shadow, chrome, and endpoint pixels use stable reusable planes", () => {
  assert.match(transition, /UIView\* _outerStyleView/);
  assert.match(transition, /UIView\* _chromeStyleView/);
  assert.match(transition, /UIView\* _innerClipView/);
  assert.match(transition, /UIView\* _borderStyleView/);
  assert.match(transition, /applyShadowStyle/);
  assert.match(transition, /applyChromeStyle/);
  assert.doesNotMatch(updateStyle, /addSubview:_chromeStyleView/);
  assert.doesNotMatch(updateStyle, /addSubview:_borderStyleView/);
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
  assert.match(node, /isReactContainer/);
  assert.match(node, /RCTViewComponentView/);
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

test("hierarchy captures default below the immutable hard cap", () => {
  assert.match(node, /RNSE_MAX_CAPTURE_PIXELS 4194304\.0/);
  assert.match(node, /RNSE_DEFAULT_HIERARCHY_CAPTURE_PIXELS 2097152\.0/);
  assert.match(node, /RNSharedElementCaptureScaleWithPixelBudget/);
  assert.match(node, /RNSharedElementCaptureScale/);
  assert.match(
    node,
    /format\.scale = RNSharedElementCaptureScaleWithPixelBudget/,
  );
});

test("serialized style is a baseline and observable mounted values win", () => {
  assert.match(component, /RNSEStyleConfigFromJSON/);
  assert.match(component, /nodeStyle == _appliedNodeStyle\[slot\]/);
  assert.match(node, /initWithView:view\s*styleConfig:_styleConfig/);
  assert.match(style, /- \(void\)applyStyleConfig:/);
  assert.match(style, /config\[@"backgroundColor"\]/);
  assert.match(style, /@"borderTopLeftRadius"/);
  assert.match(style, /@"borderBottomRightRadius"/);
  assert.match(style, /config\[@"borderStyle"\]/);
  assert.match(style, /rctView\.borderStyle == RCTBorderStyleUnset/);
  assert.match(style, /style\.borderStyle = style1\.borderStyle/);
  assert.match(style, /effectiveUserInterfaceLayoutDirection/);
  const capture = style.slice(
    style.indexOf("- (instancetype)initWithView:(UIView*)view"),
    style.lastIndexOf("- (void)applyStyleConfig:"),
  );
  const fallback = capture.indexOf("[self applyStyleConfig:styleConfig]");
  assert.ok(fallback >= 0);
  assert.ok(capture.indexOf("UIColor *mountedBackground", fallback) > fallback);
  assert.ok(
    capture.indexOf("RNSharedElementLayerHasBorderRepresentation", fallback) >
      fallback,
  );
  assert.ok(
    capture.indexOf("RNSharedElementLayerHasShadowRepresentation", fallback) >
      fallback,
  );
  assert.ok(
    capture.indexOf("RNSharedElementLayerCornerRadii", fallback) > fallback,
  );
  assert.match(style, /if \(mountedBackground != nil\)/);
  assert.match(style, /if \(\[view isKindOfClass:\[UIImageView class\]\]\)/);
  assert.doesNotMatch(style, /_borderLayer/);
  assert.doesNotMatch(node, /NSJSONSerialization/);
  assert.doesNotMatch(transition, /NSJSONSerialization/);
});

test("Fabric host subclasses share the React-container capture path", () => {
  assert.match(node, /NSClassFromString\(@"RCTViewComponentView"\)/);
  assert.match(node, /\[view isKindOfClass:fabricViewClass\]/);
  assert.match(
    node,
    /RNSharedElementIsReactContainer\(view\) &&\s*!view\.subviews\.count && !view\.layer\.sublayers\.count/,
  );
});
