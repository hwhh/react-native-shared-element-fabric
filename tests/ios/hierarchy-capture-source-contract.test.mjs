import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) =>
  readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");

const node = read("ios/RNSharedElementNode.m");
const sharedElement = read("src/SharedElement.tsx");
const props = read("src/internal/transitionProps.ts");

test("hierarchy capture is an explicit backdrop-only endpoint policy", () => {
  assert.match(sharedElement, /captureMode\?: SharedElementCaptureMode/);
  assert.match(sharedElement, /hierarchyCapturePixelBudget\?: number/);
  assert.match(props, /nativeCaptureMode\[node\.captureMode \?\? "default"\]/);
  assert.match(node, /RNSharedElementCaptureModeHierarchy/);
  assert.match(node, /RNSharedElementCaptureHierarchy\(\s*view,/);
  assert.match(node, /RNSharedElementCaptureScaleWithPixelBudget/);
});

test("iOS uses a render-server hierarchy only where UIKit can populate it", () => {
  const hierarchyCapture = node.slice(
    node.indexOf(
      "static RNSharedElementContent *RNSharedElementCaptureHierarchy",
    ),
    node.indexOf(
      "static BOOL RNSharedElementLayerHasUnrepresentedImageEffects",
    ),
  );

  assert.match(
    hierarchyCapture,
    /if \(!RNSharedElementIsReactContainer\(view\)\)/,
  );
  assert.match(hierarchyCapture, /\[view snapshotViewAfterScreenUpdates:NO\]/);
  assert.match(hierarchyCapture, /type:RNSharedElementContentTypeSnapshotView/);
  assert.match(hierarchyCapture, /includesChrome:YES/);
  assert.doesNotMatch(hierarchyCapture, /renderInContext/);
});

test("Fabric and declined replicants use committed UIKit hierarchy drawing", () => {
  const hierarchyCapture = node.slice(
    node.indexOf(
      "static RNSharedElementContent *RNSharedElementCaptureHierarchy",
    ),
    node.indexOf(
      "static BOOL RNSharedElementLayerHasUnrepresentedImageEffects",
    ),
  );

  assert.match(
    hierarchyCapture,
    /\[view drawViewHierarchyInRect:bounds afterScreenUpdates:NO\]/,
  );
  assert.doesNotMatch(
    hierarchyCapture,
    /drawViewHierarchyInRect:bounds afterScreenUpdates:YES/,
  );
  assert.match(
    hierarchyCapture,
    /RNSharedElementAnalyzeHierarchyPixels\(\s*image,\s*&hasVisiblePixel,\s*&hasContentVariation\)/,
  );
  assert.match(hierarchyCapture, /RNSharedElementHierarchyInteriorCrop/);
  assert.match(hierarchyCapture, /fallbackInteriorVariation/);
  assert.match(hierarchyCapture, /view\.subviews\.count > 0/);
  assert.match(hierarchyCapture, /view\.layer\.sublayers\.count > 0/);
  assert.match(
    hierarchyCapture,
    /type:RNSharedElementContentTypeSnapshotImage/,
  );
  assert.match(
    hierarchyCapture,
    /modelLayerFallbackCandidate = fallbackCandidate/,
  );
  assert.match(hierarchyCapture, /image = modelLayerFallbackCandidate/);
});

test("each pending hierarchy consumer owns a separate snapshot object", () => {
  const updateContent = node.slice(
    node.indexOf("- (void) updateContent"),
    node.indexOf("- (RNSharedElementNodeRequest*)requestStyle"),
  );

  assert.match(
    updateContent,
    /for \(NSUInteger index = 0; index < _contentRequests\.count; index\+\+\)/,
  );
  assert.match(
    updateContent,
    /RNSharedElementCaptureHierarchy\(\s*view,\s*_nodeKey\.hierarchyCapturePixelBudget\)/,
  );
  assert.match(updateContent, /didLoadContent:contents\[index\]/);
});

test("chrome capture owns style geometry without descendant pixels", () => {
  const chromeCapture = node.slice(
    node.indexOf("static RNSharedElementContent *RNSharedElementCaptureChrome"),
    node.indexOf(
      "static BOOL RNSharedElementLayerHasUnrepresentedImageEffects",
    ),
  );

  assert.match(chromeCapture, /\[\[UIView alloc\] initWithFrame:CGRectZero\]/);
  assert.match(chromeCapture, /dummyView\.opaque = NO/);
  assert.match(
    chromeCapture,
    /dummyView\.backgroundColor = UIColor\.clearColor/,
  );
  assert.match(chromeCapture, /type:RNSharedElementContentTypeSnapshotView/);
  assert.match(chromeCapture, /includesChrome:NO/);
  assert.doesNotMatch(
    chromeCapture,
    /subviews|sublayers|drawViewHierarchy|renderInContext/,
  );
});

test("each pending chrome consumer owns a separate empty content view", () => {
  const updateContent = node.slice(
    node.indexOf("- (void) updateContent"),
    node.indexOf("- (RNSharedElementNodeRequest*)requestStyle"),
  );

  assert.match(updateContent, /RNSharedElementCaptureModeChrome/);
  assert.match(
    updateContent,
    /for \(NSUInteger index = 0; index < _contentRequests\.count; index\+\+\)/,
  );
  assert.match(updateContent, /RNSharedElementCaptureChrome\(\)/);
  assert.match(updateContent, /didLoadContent:contents\[index\]/);
});
