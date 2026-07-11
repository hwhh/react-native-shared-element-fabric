# Build Plan — Faithful Multi-Content Shared-Element Flight (Fabric / RN 0.86 / Expo 57)

Goal: make the Fabric shared-element primitive carry **every** content type — image, text/composite, custom-styled, SVG, and live/dynamic (video/map/Lottie/GL) — with matched fidelity on iOS and Android. The plan is grounded in the four native maps (iOS/Android content pipelines, image hardening) and the JS + live-design specs.

The two platforms start from **structurally different** clone strategies, and this drives every decision below:

- **iOS** takes a *real* `snapshotViewAfterScreenUpdates:NO` replicant (`RNSharedElementNode.m:301`) — a true frozen raster. Container chrome rides `RNSharedElementStyle` separately (`applyStyle:377-391`), so composite fidelity is largely already there; the raster just gets frame-stretched with no aspect math.
- **Android** has **no snapshot at all**. GENERIC is a per-frame `mContent.view.draw(canvas)` (`RNSharedElementDrawable.java:336-338`) of the still-attached, alpha-0 source, rasterized once at source size onto a hardware layer then non-uniformly stretched (`RNSharedElementView.java:55-72`). This is the root cause of text/composite garble and blank SurfaceView video.

So Android needs a *new capture primitive*; iOS needs *aspect + dual-endpoint* fixes. Live mode is new code on both.

---

## 1. Per-content-type plan table

| Content type | Current state (iOS / Android) | Concrete change (iOS / Android) | Key files | Risk | New code vs validation-only |
|---|---|---|---|---|---|
| **Image** (`rawImage`) | Fully wired both sides but per prior audit **never actually flown**. iOS: KVO on `image` keyPath + retry loop, full `layoutForRect:contentMode:` aspect pipeline (`RNSharedElementContent.m:67-106`). Android: draws live Fresco hierarchy (`drawReactImageView:237-280`); load-gate uses brittle `controller.toString().contains("fetchedImage=0,")` (`RNSharedElementContent.java:21`); `scaleType` defaults to `FIT_XY` (`RNSharedElementStyle.java:49`) but RN `<Image>` defaults `cover`. | iOS: guard lazily-mounted inner `UIImageView` so `image` KVO doesn't attach to nil (`RNSharedElementContent.m:41`); verify late-decode `_secondaryImageView` cross-fade (`Transition.m:242`) and that move's larger-area heuristic (`Transition.m:229-233`) doesn't drop a late hi-res end image. Android: **delete the toString hack**, make the already-wired `onFinalImageSet` listener (`RNSharedElementNode.java:352-384`) the single readiness source; change default `scaleType` → `CENTER_CROP`; snapshot/copy the drawable instead of mutating the live hierarchy each frame (`RNSharedElementDrawable.java:254-279`). | iOS: `RNSharedElementContent.m`, `RNSharedElementNode.m`, `RNSharedElementTransition.m`. Android: `RNSharedElementContent.java`, `RNSharedElementNode.java`, `RNSharedElementStyle.java`, `RNSharedElementDrawable.java` | med | Mostly **validation** + small hardening code; no new type. |
| **Text / composite / custom-styled** | iOS: faithful glyph/gradient capture into replicant view; chrome rides `RNSharedElementStyle`. **But**: move only ever shows ONE snapshot (`contentView1` from `startItem.content`, `Transition.m:539-549`); end content ignored → START raster stretched edge-to-edge; and snapshot has **no aspect math** (`sizeForRect`/`layoutForRect` early-return for non-RawImage, `RNSharedElementContent.m:62,70`). Android: **garbles** — upscale-blur + shear from single source-size raster on a stretched hardware layer. | iOS: (a) in MOVE branch also resolve+add `contentView2` for the END node and cross-dissolve start→end (mirror fade branch `553-554`, keep move geometry); (b) record captured snapshot size and remove the RawImage-only early-return so `contentMode`/resize applies. Android: **add a real snapshot** — `Bitmap snapshot` field, `source.draw(new Canvas(bmp))` (or `PixelCopy` for HW-layer children), new `ViewType.SNAPSHOT` + `drawSnapshot()` clean bitmap blit at `getBounds()`, and **exclude SNAPSHOT from `useGPUScaling`** (`RNSharedElementView.java:55-56`) so it re-lays-out at interpolated size. Capture at `max(source,target)` size (both styles available in `updateLayout:241`). | iOS: `RNSharedElementTransition.m`, `RNSharedElementContent.m`, `RNSharedElementNode.m`. Android: `RNSharedElementContent.java`, `RNSharedElementDrawable.java`, `RNSharedElementView.java`, `RNSharedElementNode.java` | iOS low / Android med | **New code** (Android snapshot primitive is the centerpiece — see §2). |
| **SVG** (`react-native-svg`) | iOS: `RNSVGSvgView` is neither image nor empty `RCTView` → silently falls to generic snapshot (`:301`), rides stretched raster (vector crispness + aspect lost). Android: `SvgView` falls to GENERIC (`Drawable.java:215`), same upscale-blur. | iOS (cheap/robust first): detect `RNSVGSvgView` by class in `updateContent` and `renderInContext:` its layer → `UIImage` emitted as **RawImage**, so it flows through the crisp aspect/resize pipeline. Android: detect `com.horcrux.svg.SvgView` via reflection in `getViewType`, capture a `Picture` (`toPicture()`) → new `ViewType.SVG`, `canvas.drawPicture()` inside `getBounds()`, exclude from `useGPUScaling` so it **re-rasterizes crisply at interpolated size**. Fallback: target-res bitmap if `Picture` API absent. Reserve full reparent (live) for pinch-crisp needs. | iOS: `RNSharedElementNode.m`, `RNSharedElementContent.m`, `RNSharedElementTypes.h`. Android: `RNSharedElementDrawable.java`, `RNSharedElementContent.java`, `RNSharedElementNode.java` | med | **New code** (small detection branch + capture; reuses image/snapshot draw paths). |
| **Live / dynamic** (video, map, GL, Lottie) | iOS: frozen `snapshotViewAfterScreenUpdates:NO` → plays as a stale still; real view `.hidden` for whole flight (`Node.m:234-243`). Android: GENERIC `view.draw(canvas)` is **blank/black** for SurfaceView-backed video/map/GL (separate compositor surface); canvas-drawn Lottie/animated-SVG **already animate** via per-frame `draw(canvas)`. No reparent/host path either side; no restore hook. | **New `live` mode: BORROW → DRIVE → RETURN** the real view (never snapshot). Default **host-in-place** (raise Z, lift ancestor clipping, drive transform each frame); **reparent into `_innerClipView`/overlay ViewGroup** only for the rounded-card case. iOS reparent is safe (layers keep rendering); Android reparent is safe only for **TextureView/canvas**, **never SurfaceView**. Classify canvas-drawn views as live-canvas (stay on GENERIC, don't freeze). See §3. | iOS: `RNSharedElementTypes.h`, `RNSharedElementContent.*`, `RNSharedElementNode.*`, `RNSharedElementTransition.*`, `RNSharedElementTransitionComponentView.mm`. Android: `RNSharedElementNode.java`, `RNSharedElementTransition.java`, `RNSharedElementView.java`, `RNSharedElementContent.java`, `RNSharedElementTypes.java`, `RNSharedElementTransitionManager.java` | high | **New code** — the big new capability. |
| *(enabling)* **Dead `snapshotImage`** | iOS: draw side fully wired (`Transition.m:226`) but only producer is commented out (`Node.m:304-313`) — disabled because `drawViewHierarchyInRect afterScreenUpdates:YES` caused on-screen artifacts. Android: no equivalent. | Revive as a **layer-based** `renderInContext:` rasterizer (dodges the documented `:YES` artifact) to serve as the shared "flatten hierarchy → RawImage" primitive that SVG and any composite-fidelity fallback reuse. Or delete if SVG lands via its own branch. | `RNSharedElementNode.m`, `RNSharedElementContent.m`, `RNSharedElementTransition.m` | low | Small **enabling** code (reuses full RawImage pipeline). |

---

## 2. The generic-snapshot hardening (the shared lift)

One change bucket raises **text, composite, custom-styled, and SVG** together, because all four currently fall through to each platform's generic path. The platforms need *opposite* fixes:

### Android — replace live-draw with a true snapshot (the real gap)
Today there is no capture step at all; `RNSharedElementContent` holds only `{view,size}`. The fix:

1. Add `Bitmap snapshot` to `RNSharedElementContent`; after size is known in `fetchInitialContent` (`RNSharedElementNode.java:298-304`), allocate `Bitmap.createBitmap(w,h,ARGB_8888)` and `source.draw(new Canvas(bmp))` once. For hardware-layer / SurfaceView children that `view.draw()` can't reach, use **`PixelCopy.request(window, bmp, cb, handler)`** (API24+, async) as the capture primitive.
2. Add `ViewType.SNAPSHOT` (`Drawable.java:32-37,199-216`) + `drawSnapshot()` doing `canvas.drawBitmap(snapshot, srcRect, getBounds(), paint)` — a clean blit at interpolated bounds each frame, exactly like `drawPlainView`.
3. **Crucially, exclude SNAPSHOT from `useGPUScaling`** (`RNSharedElementView.java:55-56`) so it takes the else-branch (`:120-126`) that re-lays-out at interpolated size, instead of the anamorphic hardware-layer stretch that causes the blur/shear.
4. **Capture at `max(sourceSize, targetSize)`** once the end-node style is available (both styles arrive in `updateLayout:241`) to avoid upscale blur.

**Tradeoffs:** freezes one frame (fine for text/labels/icons); a single bitmap still shears if aspect ratio changes mid-flight — mitigate by cross-fading start/end snapshots rather than stretching one (capture-per-size is correct but costly). Cost is one bitmap alloc + software draw at press. SurfaceView children still need PixelCopy or the live path.

### iOS — the snapshot is already faithful; fix aspect + dual-endpoint
iOS already captures glyphs/gradients into a real replicant and interpolates chrome via `RNSharedElementStyle`. Two surgical fixes:

1. **Aspect:** record the captured snapshot's size on the content object and **remove the RawImage-only early-return** in `-sizeForRect`/`-layoutForRect` (`RNSharedElementContent.m:62,70`) so `contentMode`/resize applies and text stops distorting under non-uniform scale.
2. **Dual-endpoint:** in the MOVE branch, also resolve+add `contentView2` for the END node and cross-dissolve (mirror the fade branch's `553-554`, keep move geometry) — today move ignores `endItem.content` entirely and keys strictly off `startItem.content` (`Transition.m:539-550`), so an end-only-resolved node renders blank.

Keep `afterScreenUpdates:NO` (the `:YES` artifact warning at `Node.m:307` still holds); seed the snapshot earlier via the existing retry loop.

### SVG rides this bucket
On both platforms SVG is "generic + crisp re-rasterization": iOS `renderInContext:` → RawImage; Android `Picture` re-drawn at `getBounds()` with `useGPUScaling` off. Both reuse the snapshot/image draw machinery above — SVG is a thin detection branch on top of the hardening, not a separate subsystem.

---

## 3. The live/dynamic architecture (the big new capability)

**Contract:** `live` mode does **not** snapshot. It **BORROWS** the one real, guaranteed-live view, **DRIVES** its geometry each frame inside the overlay's moving/rounded window, and **RETURNS** it to its exact origin before relinquishing control. Because there is exactly one real view, live mode is inherently a **single-element MOVE** (a requested cross-fade degrades to move); the *other* endpoint keeps the snapshot/hidden treatment and is revealed at the end.

**Which view to borrow:** always the **outgoing/source** screen's view — it's guaranteed laid-out and live at t=0 (the destination may be un-laid-out / media un-buffered). Fly it source→dest geometry; at `nodePosition≈1` do a **same-frame handoff**: reveal the destination's now-mounted real view AND return the borrowed source view on the same frame so the swap is invisible. Invariant: **idempotent + reversal-safe** (interactive/cancelled back must also restore).

**Two execution strategies:**
- **(1) Host-in-place (default, both platforms)** — leave the view where Fabric mounted it; raise Z, temporarily disable ancestor clipping, drive translate/scale from the interpolated rect. Sidesteps Fabric view-registry desync (iOS) and surface destruction (Android). **Limitation:** cannot escape an ancestor with rounded `overflow:hidden`. Detection = walk ancestors along the flight path; if none clip, host-in-place.
- **(2) Reparent into the overlay's rounded clip view (fallback)** — required for the rounded-card container transform.

### iOS mechanics
- **Detect:** `liveResolvers` class registry beside `_imageResolvers` (`Node.m:56-61`) for expo-video/expo-av, `AIRMapView`/`RCTMGLMapView`, `LottieAnimationView`, GL/Metal — **plus an explicit JS opt-in** so apps aren't at the mercy of class-name drift.
- **Content:** new `RNSharedElementContentTypeLive` carrying the **real `UIView`** + restore record `{superview, index, frame, transform, layer.anchorPoint, autoresizingMask, wasHidden, userInteractionEnabled}` — instead of `snapshotViewAfterScreenUpdates` (`:301`) and instead of `setHideRefCount` hiding (`:234-243`).
- **Drive:** in `-updateStyle`, host-in-place raises `V.layer.zPosition` + lifts ancestor `clipsToBounds`/`masksToBounds` and sets `V.frame` from the same interpolated `contentFrame` used for `contentView1` (`544-549`); reparent adds `V` into `_innerClipView`. `V.transform=identity`, `userInteractionEnabled=NO`. `resize` governs: auto/stretch → re-layout at interpolated size (maps/Lottie re-render crisply); clip/none → baseline layer scale. Rounded clip + border/shadow come free from `_innerClipView`/`_outerStyleView`.
- **Restore:** synchronously in `-removeFromSuperview` (`:81-88`) **and** `-prepareForRecycle` (`ComponentView.mm:197-214`), reinserting at `min(index, subviews.count)` and restoring transform/anchorPoint/mask/hidden/interaction/ancestor-clip. **Top iOS risk:** Fabric's mounting layer still believes `V` is a child of its ComponentView; a reparent that outlives a Fabric mutation desyncs the registry → **prefer host-in-place, reparent only for the rounded card, always return `V` synchronously before the next mount.** Also suspend the node's bounds/frame KVO (`addStyleObservers:178-182`) while hosted so reparent frame mutations don't storm `updateStyle`. AVPlayer-specific alternative: a second `AVPlayerLayer` sharing the same `AVPlayer` (a CALayer has one superlayer, so true "keep playing" otherwise requires moving the view).

### Android mechanics
- **Classify backing kind** in `RNSharedElementNode.java`: **canvas-drawn** (Lottie/animated-SVG → already live via GENERIC `draw(canvas)`, keep), **TextureView-backed**, or **SurfaceView-backed** (walk for SurfaceView/GLSurfaceView/TextureView).
- **Host-in-place (default)** in `RNSharedElementTransition.updateLayout` (`:184`): drive the real view's `setTranslationX/Y` + `setScaleX/Y` (pivot 0,0) + `setZ(big)` from the interpolated rect; walk ancestors `setClipChildren(false)`/`setClipToPadding(false)` (record + restore); rounded corners via `ViewOutlineProvider` + `setClipToOutline(true)`. Do **not** draw live items into `mStartView`'s canvas.
- **Reparent fallback (TextureView/canvas only):** `removeView` → overlay `addView`; TextureView is a normal hardware-layer view so it clips/rounds/scales cleanly. Install a **retaining `SurfaceTextureListener`** returning `false` from `onSurfaceTextureDestroyed` so the reparent-induced detach doesn't black the texture.
- **SurfaceView constraint — NEVER reparent** (destroys+recreates the surface → black flash, squashed video, audio-before-video; ExoPlayer #1599/#5825). Host-in-place only; rounded clipping of a SurfaceView is limited. Fallback ladder: (a) prefer **TextureView backing** where the player exposes a surface-type prop (expo-video/ExoPlayer); (b) accept **rectangular clip** during flight; (c) **snapshot-first-frame + fade** for the SurfaceView endpoint when a rounded container-transform is mandatory.
- **Restore:** reset translation/scale/Z/outline + every ancestor's recorded `clipChildren`/`clipToPadding`; if reparented, `addView` back to original parent at original index with original `LayoutParams`. Restore in `releaseData()` (`:75-79`) / `onDropViewInstance` (`Manager.java:76-79`). Idempotent + reversal-safe.

### Top live risks
1. **Fabric registry desync** (iOS reparent outliving a commit) → host-in-place default + synchronous restore in `prepareForRecycle`.
2. **SurfaceView punch-through / destruction** (Android) → never reparent; TextureView-first; snapshot-fade fallback.
3. **Restore not running before unmount** → single authoritative restore wired into *both* teardown hooks each side; must fire before the overlay or owning screen unmounts.
4. **Destination un-buffered at t=0** → seed/mount destination early; snapshot-until-first-live-frame guard on the borrowed view.

---

## 4. JS API proposal (minimal, backwards-compatible)

Today `contentType` is **inbound-only** — chosen entirely natively, echoed to JS on `onMeasureNode` (`MeasureEvent.contentType: string`), read into `SharedElementMeasureData` (`SharedElementTransition.tsx:214-228`), and consumed only by the debug overlay. The outbound `NodeConfig` wire (`{nodeHandle, isParent, nodeStyle}`, `specs/RNSharedElementTransitionNativeComponent.ts:35-39`) carries **no** content hint. Consumers cannot signal intent per element; the only lever is the global, hard-coded, iOS-only `imageResolvers` array (`RNSharedElementTransitionView.tsx:11-17`).

Two complementary additions, ordered by risk:

### (a) Global resolver registry — the low-friction extension point (do first)
Promote the existing `NativeModule.configure({ imageResolvers })` into a real exported, typed API — **no per-frame wire change**:

```ts
// index.tsx
export function configureSharedElement(config: {
  imageResolvers?: string[];   // class paths treated as image containers
  liveResolvers?: string[];    // NEW: class paths flown live, not snapshotted
}): Promise<boolean>;
```
Give `config` a typed shape in `specs/NativeRNSharedElementTransitionModule.ts` (currently `UnsafeObject`), and honor `liveResolvers` natively alongside `_imageResolvers`. Global, backwards-compatible, and the documented way to opt view classes (expo-video, maps) into live mode without per-element wiring. **Risk: low–medium.**

### (b) Per-element opt-in prop — precise control (do when live lands)
Add optional props to `<SharedElement>` (`SharedElement.tsx`, currently forwards only `ViewProps + onNode`):

```ts
type SharedElementProps = ViewProps & {
  onNode?: (node: SharedElementNode | null) => void;
  contentType?: 'auto' | 'image' | 'snapshot' | 'svg' | 'live'; // default 'auto' = today's native sniff
  live?: boolean; // sugar for contentType="live"
};
```
Thread through `SharedElementNode` (`types.tsx`) + `nodeFromRef`, widen `NodeConfig` with a `contentTypeHint: Int32` (sentinel `0 = 'auto'`, WithDefault-style so existing callers are untouched), and emit it from `prepareNode` (`SharedElementTransition.tsx:137-180`). **Backwards-compatible:** default `'auto'` reproduces exactly today's behavior; native only overrides its own classification when the hint is non-zero. Add `'live'` (and optionally a separate `SharedElementContentMode` union so *type* stays a native classification while *mode* stays a consumer request) to `SharedElementContentType` (`types.tsx:30-34`) first as a pure, zero-risk vocabulary change. Force `animation=move` for live nodes; document that cross-fade degrades to move. **Risk: high** (frozen per-frame wire struct) — hence deferred behind the registry.

---

## 5. Recommended phasing

Ordered cheapest-highest-value first; each phase is independently shippable and device-validatable in the rnse-harness (RN 0.86). Prefer slow `withTiming` on-device to judge fidelity — the sim renders animations at low fps.

### Phase 0 — Image path proven + hardened *(lowest risk, unblocks measurement trust)*
The image path is fully wired but never flown. Delete the Android `fetchedImage=0,` toString hack → rely on the wired `onFinalImageSet` listener; flip Android default `scaleType` → `CENTER_CROP`; snapshot/copy the Fresco drawable instead of mutating the live hierarchy; iOS guard the lazily-mounted inner `UIImageView`.
**Validate on-device:** fly an `<Image source={{uri}}>` cache-primed vs cold (late-decode cross-fade, no pop); cover/contain/stretch/center matrix both platforms; confirm no flicker on the real source.

### Phase 1 — Generic-snapshot hardening *(text/composite/custom-styled — the biggest everyday win)*
Android: add the `Bitmap snapshot` + `ViewType.SNAPSHOT` + `drawSnapshot()` blit, exclude from `useGPUScaling`, capture at `max(source,target)`. iOS: add aspect handling (drop the RawImage-only early-return) + dual-endpoint cross-dissolve in MOVE.
**Validate on-device:** fly a text label and a composite avatar/card card→hero at a non-uniform scale; confirm Android glyphs are crisp (no upscale-blur/shear) and iOS text no longer distorts; confirm end-only-resolved nodes no longer render blank.

### Phase 2 — SVG *(thin branch on Phase 1's machinery)*
iOS: `RNSVGSvgView` → `renderInContext:` → RawImage. Android: `SvgView` (reflection + version guard) → `Picture` → new `ViewType.SVG`, re-rasterized at bounds, GPU scaling off. Optionally revive the dead `snapshotImage` as the shared layer-based flatten primitive.
**Validate on-device:** fly an SVG logo through a large scale change; confirm vector crispness and correct aspect (vs the old stretched raster).

### Phase 3 — Live mode, canvas-drawn first *(Lottie / animated-SVG — cheapest live win)*
Formalize canvas-drawn views as live-canvas: keep them on GENERIC (`draw(canvas)` already animates each frame), classify so they're never snapshot-frozen or reparented, and verify per-frame draw correctness. Ship the JS `'live'` vocabulary + `liveResolvers` registry (API 4a) here.
**Validate on-device:** fly a playing Lottie through the flight; confirm it keeps animating and doesn't garble.

### Phase 4 — Live mode, host-in-place *(video/map/GL where no rounded-clip ancestor)*
Add `Live` content type + restore record both platforms; **host-in-place** driver (Z-raise + ancestor-clip lift + per-frame transform); TextureView-first policy; wire the single idempotent restore into both teardown hooks (iOS `removeFromSuperview` + `prepareForRecycle`; Android `releaseData`/`onDropViewInstance`). Suspend iOS bounds KVO during hosting.
**Validate on-device:** fly a playing expo-video and a react-native-map through a flight with a non-clipping ancestor; confirm continuous playback, correct geometry, and clean restore on both forward nav and cancelled interactive back (idempotent/reversal-safe).

### Phase 5 — Live mode, reparent + rounded card *(the container transform)*
Add the reparent fallback: iOS into `_innerClipView`; Android into an overlay ViewGroup **for TextureView/canvas only**, with the retaining `SurfaceTextureListener`. Wire the SurfaceView fallback ladder (TextureView-backing prop → rectangular clip → snapshot-first-frame+fade) and destination-early-seed / snapshot-until-first-live-frame guard. Ship the per-element `<SharedElement contentType="live">` prop (API 4b) here since precise opt-in now matters most.
**Validate on-device:** the rounded card→hero container transform with live video; confirm rounded clipping holds, no black flash / squashed video / audio-before-video on Android SurfaceView (fallback engages), and Fabric doesn't desync/crash across the mount at handoff.

**Sequencing rationale:** Phases 0–2 are self-contained fidelity fixes on existing draw paths (ship value immediately, no lifecycle risk). Phase 3 is "live" with zero new native hosting. Phases 4–5 introduce borrow/return lifecycle in ascending risk — host-in-place before reparent, rectangular before rounded, registry opt-in before the frozen-wire per-element prop — so the highest-risk Fabric-reparent work lands last, on top of a validated stack.