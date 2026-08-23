# Supported boundary

This fork is a focused Fabric primitive for Expo SDK 57 / React Native 0.86.
The support contract is intentionally executable: a capability is supported only
when it has native tests or deterministic harness coverage on both iOS and Android.

## Platforms and drivers

| Area        | Supported   | Boundary                                                              |
| ----------- | ----------- | --------------------------------------------------------------------- |
| iOS         | Yes         | Fabric, iOS 16.4+, C++20                                              |
| Android     | Yes         | Fabric, API 24+                                                       |
| RN Animated | Yes         | Root primitive API; native-driver compatibility                       |
| Reanimated  | Yes         | Optional `/reanimated` entry point; Reanimated 4.5 / Worklets 0.10.1+ |
| Paper       | No          | React Native 0.86 removed the usable Paper target                     |
| Windows     | No          | The stale upstream C# implementation is not packaged                  |
| Web         | Unqualified | Historical source is retained, but it is not a release-gated platform |
| Flow        | No          | TypeScript declarations are the supported type contract               |

Both animation drivers write the same native `nodePosition` prop. Native code—not
the driver—owns exact Fabric identity, capture, geometry, clipping, style extraction,
render planes, endpoint visibility, and restoration.

## Primitive feature parity

| Capability                                  | iOS                                                         | Android                                                  |
| ------------------------------------------- | ----------------------------------------------------------- | -------------------------------------------------------- |
| `move`, `fade`, `fade-in`, `fade-out`       | Yes                                                         | Yes                                                      |
| `auto`, `stretch`, `clip`, `none`           | Yes                                                         | Yes                                                      |
| All ten alignments including `auto`         | Yes                                                         | Yes                                                      |
| Image `resizeMode` / intrinsic geometry     | Yes                                                         | Yes, with snapshot fallback for unsupported drawables    |
| Text and static composite views             | Immutable raster capture                                    | Immutable raster capture                                 |
| Fixed-geometry hierarchy backdrop           | UIKit replicant or bounded committed hierarchy raster       | Forced immutable full-view capture                       |
| Style-only chrome surface                   | Empty per-consumer content view + interpolated style planes | Bitmap-free content metadata + interpolated style planes |
| Background, border, radius, opacity, shadow | Interpolated native chrome plane                            | Interpolated native chrome plane                         |
| Scroll/ancestor clipping                    | Yes                                                         | Yes                                                      |
| Measurement and debug events                | Yes                                                         | Yes                                                      |
| Exact recycled-host rejection               | `(surfaceId, tag, generation)`                              | `(surfaceId, tag, generation)`                           |
| Native-only detach/re-attach                | Zero availability then same generation                      | Zero availability then same generation                   |
| Atomic visibility restoration               | Reference-counted leases                                    | Reference-counted leases                                 |

Static images, text, and composite/styled React Native views are the content contract.
Transparent images use complementary alpha composition; an opaque-photo optimization
is enabled only when both native image descriptors prove that they are opaque and
their evaluated pixel planes cover the same region.
Immutable raster captures have a 4,194,304 ARGB-pixel hard cap (16 MiB per endpoint).
Semantic captures use that full ceiling. Fixed-geometry hierarchy backdrops default to
2,097,152 pixels (8 MiB), can request a lower ceiling through
`hierarchyCapturePixelBudget`, and may opt back up to the hard cap. iOS retains a
lightweight UIKit replicant only for non-React native views. Fabric hierarchy backdrops
use the bounded raster path; if UIKit cannot replay presentation pixels, the nonblank
model-layer fallback can omit render-server-only effects such as live blur.
`captureMode="chrome"` deliberately excludes descendant, image, text, and live-effect
pixels; it preserves only the style properties represented by the native chrome plane.

Dynamic compositor surfaces—video, maps, GL, `SurfaceView`, and continuously animated
content—are not borrowed or reparented. A frozen raster may be possible for some
implementations, but live playback is not a supported capability in this release.

## Navigation boundary

The primitive is navigator-neutral. The companion package provides:

- a deterministic native-stack coordinator with one Reanimated UI-thread clock; and
- an isolated legacy JS-stack compatibility adapter driven by React Native Animated.

Native-stack owns neither interactive swipe progress nor a continuous navigator
transition value, so coordinated native-stack routes disable the competing navigator
animation and gesture. Interactive swipe-to-pop remains a JS-stack capability unless an
app supplies its own gesture/progress protocol.

## Release gate

Every release must pass:

1. immutable dependency install, TypeScript, ESLint, Jest, codegen, build, and package
   tarball inspection;
2. native iOS and Android compilation against React Native 0.86;
3. deterministic harness scenarios for every animation and resize mode, representative
   alignments, images (including transparency), text, composites, styles, clipping,
   endpoint recycling, native-only detach, rapid requests, timeout, and restoration;
4. open and close flows in CoPAY's ExpenseList and GroupList native-stack integration;
5. frame cadence, capture latency, and memory evidence on release hardware before an
   unqualified production-performance claim.

Simulator recordings are functional evidence, not proof of device GPU or memory
performance. Release-device profiling remains mandatory for an App-Store-quality signoff.
