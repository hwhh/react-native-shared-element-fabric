# @hwhh/react-native-shared-element <!-- omit in toc -->

Native shared element transition _"primitives"_ for react-native 💫

> **New Architecture (Fabric) fork.** This is a maintained fork of
> [react-native-shared-element](https://github.com/IjzerenHein/react-native-shared-element)
> targeting **Expo SDK 57 / React Native 0.86**. The native primitive preserves
> the upstream animation, resize, alignment, clipping, and measurement API. The
> supported package boundary is Fabric on iOS and Android; see the
> verification commands below for the executable contract.

This library in itself is not a Navigation- or Router library. Instead, it provides a set of comprehensive full native building blocks for performing shared element transitions in Router- or Transition libraries. A compatible React Navigation binding is released separately as a private GitHub package.

## Index <!-- omit in toc -->

- [New Architecture (Fabric) support](#new-architecture-fabric-support)
  - [Requirements](#requirements)
  - [Installation](#installation)
  - [Codegen & autolinking](#codegen--autolinking)
  - [The `"react-native"` package field must point to `src`](#the-react-native-package-field-must-point-to-src)
  - [Migrating to the new architecture](#migrating-to-the-new-architecture)
- [What changed in this fork](#what-changed-in-this-fork)
- [Supported boundary](#supported-boundary)
- [Motivation](#motivation)
- [Basic usage](#basic-usage)
- [How it works](#how-it-works)
- [API Documentation](#api-documentation)
  - [SharedElement](#sharedelement)
  - [SharedElementTransition](#sharedelementtransition)
  - [Transitions effects](#transitions-effects)
- [Example app](#example-app)
- [License](#license)
- [Credits](#credits)

## New Architecture (Fabric) support

This fork targets the New Architecture. Both the endpoint host and transition overlay are
codegen Fabric views (iOS `RCTViewComponentView` subclasses and Android Fabric view
managers), so endpoint identity comes from the mount pipeline instead of a window search
or a process-global React tag.

Paper is not shipped or supported. New Architecture is a hard requirement.

### Requirements

| Requirement       | Value                                                                                       |
| ----------------- | ------------------------------------------------------------------------------------------- |
| Architecture      | New Architecture (Fabric) — required                                                        |
| React Native      | 0.86 (validated on Expo SDK 57)                                                             |
| iOS               | Deployment target **16.4** minimum                                                          |
| C++               | **C++20** (`CLANG_CXX_LANGUAGE_STANDARD = c++20`) — pulled in by the React renderer headers |
| Peer dependencies | `react`, `react-native`                                                                     |

### Installation

This Fabric fork is published privately through GitHub Packages as
`@hwhh/react-native-shared-element`. Give the consuming repository access to the package,
then configure the `@hwhh` scope. For Yarn 4, add this to `.yarnrc.yml`:

```yaml
npmScopes:
  hwhh:
    npmRegistryServer: "https://npm.pkg.github.com"
    npmAlwaysAuth: true
    npmAuthToken: "${GITHUB_PACKAGES_TOKEN-}"
```

For npm, use `.npmrc` instead:

```ini
@hwhh:registry=https://npm.pkg.github.com
//npm.pkg.github.com/:_authToken=${GITHUB_PACKAGES_TOKEN}
```

For local development, `GITHUB_PACKAGES_TOKEN` must be a GitHub personal access token
with `read:packages` permission and access to the private package. In GitHub Actions, use
the consuming repository's `GITHUB_TOKEN` after granting that repository package read
access. Install the pinned prerelease:

```bash
yarn add @hwhh/react-native-shared-element@0.9.0-rc0-fabric.7
```

Do not install the unscoped `react-native-shared-element` package: that name resolves to
the upstream implementation, not this Fabric release.

iOS — install the pod (autolinked):

```bash
cd ios && pod install
```

There is no manual linking step. The podspec calls React Native 0.86's
`install_modules_dependencies`, which wires React-RCTFabric, ReactCommon,
React-Codegen, folly, the codegen build phase, and the
`-DRCT_NEW_ARCH_ENABLED` flag.

> This library is not shipped with Expo Go. To use it in an Expo project, [create a
> development build](https://docs.expo.dev/develop/development-builds/create-a-build).

### Codegen & autolinking

The native view is described by a codegen spec. The relevant `package.json` fields are:

```jsonc
{
  "codegenConfig": {
    "name": "RNSharedElementSpec",
    "type": "all",
    "jsSrcsDir": "src/specs",
    "android": { "javaPackageName": "com.ijzerenhein.sharedelement" },
    "ios": {
      "componentProvider": {
        "RNSharedElementHost": "RNSharedElementHostComponentView",
        "RNSharedElementTransition": "RNSharedElementTransitionComponentView",
        "RNSharedElementProgressHub": "RNSharedElementProgressHubComponentView",
      },
    },
  },
}
```

RN codegen reads the TypeScript specs in `src/specs` and generates the native Fabric
interfaces (`RNSharedElementSpec`) at build time. Autolinking registers both component
views, so no additional configuration is needed in the host app.

### The `"react-native"` package field must point to `src`

`package.json` sets:

```json
"react-native": "src/index.tsx"
```

**This is load-bearing — do not change it to the compiled output.** Metro must bundle the
_typed_ codegen spec from `src/`. If the app resolves the pre-compiled (`tsc`-emitted) spec
instead, the TypeScript types have already been stripped and Fabric cannot generate the
view config for `RNSharedElementTransition` — the component fails to register at runtime.
Shipping only the compiled spec breaks the New Architecture. The `main`/`types` fields still
point at the built output for non-Metro consumers; only Metro follows `"react-native"`.

### Migrating to the new architecture

If you are coming from the upstream (old-architecture) package:

1. **Enable the New Architecture** in the host app (Expo SDK 57 / RN 0.86 has it on by
   default; otherwise set `newArchEnabled`).
2. **Bump build settings:** iOS deployment target to **16.4**, and ensure the app builds
   with **C++20**.
3. **Existing primitive usage remains compatible** — `<SharedElement>`,
   `<SharedElementTransition>` and `nodeFromRef` retain the upstream API. New coordinators
   can additionally use `transitionId`, `active`, `retainCapture`, `refreshRetainedEnd`,
   `concealStart`, `concealEnd`, `moveContent`, and `onLifecycle` for deterministic
   session ownership.
4. **`react-native reset-cache` / clean pods.** Reinstall pods so the codegen build phase
   regenerates `RNSharedElementSpec`.
5. If you retain the legacy JS-stack adapter, use its documented transform-free screen
   interpolator. Native-stack applications should use the companion coordinator instead.

The matching React Navigation migration notes will be published with the companion
adapter. Until then, do not combine this lifecycle API with the upstream navigation
package, which does not own the deterministic native-stack handoff described here.

## What changed in this fork

- **Exact Fabric endpoints.** `<SharedElement>` renders a small native host registered by
  `(window, surfaceId, tag, mountGeneration)`. Recycled tags and stale async callbacks
  cannot silently resolve to a different mount. Native-only detach/reattach temporarily
  clears availability and then republishes the same generation; disposal, recycling, or
  a real surface/tag change creates the next generation.
- **Session-owned lifecycle.** `transitionId`, `active`, and `onLifecycle` expose bounded
  capture readiness, capture failure, and restoration without inferring native state from
  animation progress. `retainCapture` can keep one fully-ready session dormant for an
  interactive reverse after a route detaches. Semantic endpoint invalidation is owned by
  the coordinator.
- **Immutable content.** Native image and subtree adapters capture once per session. The
  frame renderer never traverses or mutates a live React view or Fresco hierarchy.
- **Explicit hierarchy backdrops.** `captureMode="hierarchy"` lets a coordinator retain
  one fixed-geometry native scene snapshot. iOS uses a lightweight UIKit replicant for
  ordinary native views and a bounded, committed hierarchy raster for Fabric roots;
  Android forces one baked full-view capture. If UIKit cannot replay the presentation
  hierarchy, iOS degrades to the model layer and may omit render-server-only effects.
  Ordinary shared elements retain semantic capture.
- **Style-only moving surfaces.** `captureMode="chrome"` captures endpoint geometry and
  interpolated background, border, radius, opacity, and shadow without descendant pixels.
  The complete `<SharedElement>` host is still visibility-leased, leaving a clean hole for
  a retained scene backdrop while semantic title/image/avatar endpoints fly independently.
- **Driver-neutral rendering.** The root export retains RN Animated native-driver support;
  `@hwhh/react-native-shared-element/reanimated` maps a Reanimated 4 shared value onto the same
  native engine.
- **Single-clock progress fan-out (iOS).** By default every transition plane is its own
  animated component, so a 6-plane session costs 6 Fabric commits per frame. The
  `RNSharedElementProgressHub` component collapses that to ONE commit per frame: mount one
  hidden hub per session and let every plane take its per-frame progress natively from it.
  From `@hwhh/react-native-shared-element/reanimated`:

  ```jsx
  import {
    SharedElementProgressHub,
    ReanimatedSharedElementTransition,
  } from "@hwhh/react-native-shared-element/reanimated";

  // One hub for the session — the ONLY per-frame animated component:
  <SharedElementProgressHub hubId={`expand:${sessionId}`} progress={progress} />

  // Each plane joins the hub instead of animating its own nodePosition.
  // Keep passing `progress`: Android, web, and binaries built before hub
  // support automatically fall back to the per-plane path.
  <ReanimatedSharedElementTransition
    hubId={`expand:${sessionId}`}
    progress={progress}
    start={...}
    end={...}
  />
  ```

  Contract: the hub and its planes must live in the same window; `hubId` must be unique
  per concurrent session and stable for the lifetime of a mounted plane (switching between
  hub and per-plane progress remounts the native view). While a plane is hub-driven its
  `nodePosition` prop is ignored natively. Registration is window-scoped and weak; a plane
  that mounts a frame late adopts the hub's last published position immediately. The raw
  host component is exported from the root as `RNSharedElementProgressHubView` for custom
  progress drivers. Requires a native rebuild (pod install regenerates
  `RNSharedElementSpec`, which now includes the hub component and the transition's `hubId`
  prop); Android currently accepts and ignores `hubId` (per-plane progress remains the
  Android path).

- **Build settings.** The iOS deployment target is **16.4** and C++ is **C++20**, matching
  Expo SDK 57 / React Native 0.86.
- **Fabric-only package.** Paper managers and build fallbacks are not part of the
  supported build; RN 0.86 New Architecture is required.
- **Legacy Android JS-stack requirement.** The classic slide
  interpolator on the JS `@react-navigation/stack` animates a `transform`, tripping RN
  0.86 Android's synchronous-mount transform-override assert (a debug crash). Use a
  transform-free, opacity-only card interpolator (this is also the classic shared-element
  look — the element flies while the card fades):

  ```jsx
  screenOptions={{
    cardStyleInterpolator: ({ current }) => ({
      cardStyle: { opacity: current.progress },
    }),
  }}
  ```

- **Upstream effects preserved.** `move`, all fade variants, every resize and alignment
  mode, scroll clipping, image resize modes, styled surfaces, and measurement remain in
  the native primitive. Lifecycle/session props are additive.

## Supported boundary

The maintained target is deliberately narrow: React Native 0.86 / Expo SDK 57,
Fabric, iOS 16.4+, and Android API 24+. iOS and Android ship the same animation,
resize, alignment, clipping, measurement, exact-identity, and restoration contract.
The root RN Animated adapter exists for upstream primitive compatibility; the optional
`/reanimated` adapter drives that same native renderer from a Reanimated shared value.

Static React Native images, text, composite views, and styled surfaces are captured into
immutable endpoint descriptors. Dynamic compositor surfaces such as video, maps, GL, and
live animation are not borrowed or reparented; they are outside this release's contract.
Paper, Windows, and Flow declarations are not shipped. The historical web implementation
remains in source for upstream continuity but is not a qualified release platform. See
[`docs/SUPPORT_MATRIX.md`](./docs/SUPPORT_MATRIX.md) for the exact matrix and test policy.
The ownership model and renderer invariants are documented in
[`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md).

## Motivation

Shared-element transitions add **shine** to your app but can be hard to do in practise.
It's possible to achieve some nice transitions by building custom modals and using the core `react-native` API, but this also brings with it many restrictions. Things like resizing an image or making sure no _"flicker"_ occurs even on older Android devices can be a real challenge.

This library solves that problem through an all-native implementation which is very close to the metal of the OS. It provides a set of _"primitives"_ which don't require any back-and-forth passes over the JavaScript layer. This way, the best possible performance is achieved and better image transitions can be accomplished. The following is an impression of the kinds of problems that are solved through the native implementation.

- [x] No flickering
- [x] CPU & GPU friendly
- [x] Image resizeMode transitions
- [x] Scrollview clipping
- [x] Border (radius, color, width) transitions
- [x] Background color transitions
- [x] Shadow transitions
- [x] Cross-fade transitions
- [x] Clipping reveal transitions

## Basic usage

```js
import {
  SharedElement,
  SharedElementTransition,
  nodeFromRef
} from '@hwhh/react-native-shared-element';

// Scene 1
let startAncestor;
let startNode;
<View ref={ref => startAncestor = nodeFromRef(ref)}>
  ...
  <SharedElement onNode={node => startNode = node}>
    <Image style={styles.image} source={...} />
  </SharedElement>
  ...
</View>


// Scene 2
let endAncestor;
let endNode;
<View ref={ref => endAncestor = nodeFromRef(ref)}>
  ...
  <SharedElement onNode={node => endNode = node}>
    <Image style={styles.image} source={...} />
  </SharedElement>
  ...
</View>

// Render overlay in front of screen.
// NOTE: on Fabric the transition view MUST fill its container
// (StyleSheet.absoluteFill) or it is sized 0x0.
const position = new Animated.Value(0);
<View style={StyleSheet.absoluteFill}>
  <SharedElementTransition
    start={{
      node: startNode,
      ancestor: startAncestor
    }}
    end={{
      node: endNode,
      ancestor: endAncestor
    }}
    position={position}
    animation='move'
    resize='auto'
    align='auto'
    style={StyleSheet.absoluteFill}
     />
</View>
```

## How it works

react-native-shared-element is a _"primitive"_ that runs shared element transitions
entirely natively without requiring per-frame passes over the JavaScript layer. It works by taking in a start- and end node, which are obtained using the `<SharedElement>` component.

Whenever a transition between screens occurs (e.g. performed by a router/navigator), a view in
front of the app should be rendered to host the shared element transition. The `position` prop is used to interpolate between the start- and end nodes, `0` meaning "show the start node" and `1` meaning "show the end node".

Whenever the `<SharedElementTransition>` component is rendered, it performs the following tasks:

- Measure the size and position of the provided element
- Obtain the styles of the elements
- Obtain the visual content of the elements (e.g. an image or a view snapshot)
- Render a visual copy of the start element at its current position
- Hide the original elements whenever the visual copies are on the screen
- Monitor the native progress prop and render the shared element transition accordingly
- Restore the exact original visibility state before removing the overlay on every exit

Capture is a barrier, not a side effect of the first animation frame. Progress may be
advanced only after the required immutable endpoints are ready. Every native callback is
matched to the endpoint surface and mount generation that produced it.

You typically do not use this component directly, but instead use a Router or transition
engine which provides a higher-level API. Use the matching scoped native-stack binding;
do not install the upstream navigation adapter as a substitute.

### Reanimated 4 progress

Reanimated is an optional progress driver, not a second shared-element renderer.
Import it from the explicit subpath so applications that do not install Reanimated
can continue using the root package:

```tsx
import { useSharedValue } from "react-native-reanimated";
import { ReanimatedSharedElementTransition } from "@hwhh/react-native-shared-element/reanimated";

const progress = useSharedValue(0);

<ReanimatedSharedElementTransition
  start={{ node: startNode, ancestor: startAncestor }}
  end={{ node: endNode, ancestor: endAncestor }}
  progress={progress}
  animation="move"
/>;
```

The shared value is mapped to the native `nodePosition` prop with
`useAnimatedProps`; measurement, capture, endpoint visibility, clipping, and
rendering remain in the same native engine used by React Native Animated.

## Verification

The repository pins Node, Yarn, React Native, React, Reanimated, and Worklets to
the Expo SDK 57 family. Run the full package gate with:

```bash
corepack yarn install --immutable
corepack yarn verify
```

The gate includes strict TypeScript and ESLint checks, unit tests, compiled
exports, React Native codegen schema generation, and an inspected package
tarball. Native rendering changes additionally require the sibling Expo 57
harness to build and run on fresh iOS and Android runtimes.

## API Documentation

### SharedElement

The `<SharedElement>` component accepts a single child and returns a `node` to it through the `onNode` event handler. The child must correspond to a "real" `View` which exists in the native view hierarchy.

#### Props

| Property                      | Type                                   | Description                                                                          |
| ----------------------------- | -------------------------------------- | ------------------------------------------------------------------------------------ |
| `children`                    | `element`                              | A single child component, which must map to a real view in the native view hierarchy |
| `onNode`                      | `function`                             | Event handler that sets or unsets the node-handle                                    |
| `captureMode`                 | `"default" \| "hierarchy" \| "chrome"` | Semantic capture, fixed-geometry hierarchy backdrop, or style-only surface capture   |
| `hierarchyCapturePixelBudget` | `number`                               | Optional hierarchy-only raster ceiling; ignored by semantic and chrome capture       |
| `View props...`               |                                        | Other props supported by View                                                        |

`nodeFromRef(ref)` returns a `SharedElementNode` handle for an arbitrary view ref, used to
supply the `ancestor` for a start/end node.

`chrome` never copies descendant pixels. It still conceals the complete native host subtree
while the transition clone is active, so use separate semantic shared elements for any title,
image, amount, or avatar that should remain visible over the moving surface. It follows the
normal `<SharedElement>` endpoint rule: measurement and style come from the single resolved
child, while visibility belongs to the wrapper host. Put the surface background, radius,
border, and shadow on that child.

Hierarchy backdrops default to 2,097,152 ARGB pixels (8 MiB), because their contract is a
fixed-geometry scene that is never magnified. Set `hierarchyCapturePixelBudget` to a lower
ceiling for cheaper captures, or up to the immutable 4,194,304-pixel (16 MiB) hard cap.
Semantic captures retain the full hard cap and ignore this property.

### SharedElementTransition

The `<SharedElementTransition>` component executes a shared element transition natively. It natively performs the following tasks: measure, clone, hide, animate and unhide, to achieve the best results.

> **Fabric note:** the transition renderer is absolute-fill internally. Mount it inside a
> screen-sized overlay parent (as in the basic example) so Fabric gives that overlay a
> definite containing block.

#### Props

| Property             | Type                                                       | Description                                                                                                 |
| -------------------- | ---------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `start`              | `{ node: SharedElementNode, ancestor: SharedElementNode }` | Start node- and ancestor                                                                                    |
| `end`                | `{ node: SharedElementNode, ancestor: SharedElementNode }` | End node- and ancestor                                                                                      |
| `position`           | `number` \| `Animated.Value`                               | Interpolated position (0..1), between the start- and end nodes                                              |
| `transitionId`       | `number`                                                   | Stable native session identity used to reject callbacks from superseded transitions                         |
| `active`             | `boolean`                                                  | Restores native endpoints when false while keeping the lifecycle emitter mounted                            |
| `retainCapture`      | `boolean`                                                  | Opt-in retention of a fully-ready inactive capture for same-session reactivation (default = `false`)        |
| `refreshRetainedEnd` | `boolean`                                                  | Refresh an attached END on retained reactivation while keeping START pinned (default = `false`)             |
| `concealStart`       | `boolean`                                                  | Lease START invisible while its clone renders; false leaves the real START visible (default = `true`)       |
| `concealEnd`         | `boolean`                                                  | Lease END invisible while its clone renders; false leaves the real END visible (default = `true`)           |
| `animation`          | [SharedElementAnimation](#sharedelementanimation)          | Type of animation, e.g. move start element or cross-fade between start- and end elements (default = `move`) |
| `moveContent`        | `"start"` \| `"end"`                                       | Immutable endpoint pixels rendered by `move`; geometry still interpolates START -> END (default = `start`)  |
| `resize`             | [SharedElementResize](#sharedelementresize)                | Resize behavior (default = `auto`)                                                                          |
| `align`              | [SharedElementAlign](#sharedelementalign)                  | Alignment behavior (default = `auto`)                                                                       |
| `debug`              | `boolean`                                                  | Renders debug overlays for diagnosing measuring and animations                                              |
| `onMeasure`          | `function`                                                 | Event handler that is called when nodes have been measured and snapshotted                                  |
| `onLifecycle`        | `function`                                                 | Session-scoped readiness, failure, and restoration callback                                                 |

With `retainCapture`, deactivation still restores both real endpoints immediately. Native
keeps descriptors only when every configured endpoint is ready. Reactivating the same
`transitionId` and endpoint identities always reuses the pinned START. END is reused by
default; with `refreshRetainedEnd`, an attached END is recaptured and `ready` waits for
that refresh, while a detached END still reuses its descriptor. A new identity, capture
failure, or `retainCapture={false}` releases the retained content.

`concealStart` and `concealEnd` independently control only their real endpoint's
visibility lease. They do not change capture, readiness, geometry, or clone rendering.
This lets a coordinator keep a persistent gesture-owning or scene-root host visible
while ordinary semantic and surface elements retain the default concealment behavior.

`moveContent` separates pixel identity from direction. The default `"start"` preserves
upstream MOVE behavior. A retained reverse can set `moveContent="end"`, refresh END, and
drive the same progress value from 1 back to 0. Native then flies the current detail
pixels over END -> START geometry without swapping endpoint identities or recapturing the
list card. MOVE captures pixels only for that selected owner; the opposite endpoint still
provides native style, clipping, ancestor, and geometry without a bitmap/subtree capture.
If the selected endpoint is absent, MOVE falls back to the sole available content so
one-sided transitions remain compatible. Fade variants continue capturing both endpoints.

### Transitions effects

The transition effect can be controlled using the `animation`, `resize` and `align` props.
In most cases you should leave these at their default values for the best possible results.

If however the start- and end elements are visually different, then it can make
sense to choose different values. For instance, if you are transitioning from a `<Text>`
with a `white` color to a `<Text>` with a `black` color, then using `animation="fade"` will
create a cross-fade between them.

Another case is when you have a single line of `<Text>` in the start view and a full
description in the end view. A `stretch` effect would in this case not look good, because
the end element is much larger in size compared to the start element.
In this case you can use `resize="clip"` and `align="left-top"` to create a text reveal effect.

#### SharedElementAnimation

| Animation  | Description                                                                                                  |
| ---------- | ------------------------------------------------------------------------------------------------------------ |
| `move`     | Moves one immutable endpoint's pixels between the endpoint positions (`moveContent` selects the pixel owner) |
| `fade`     | Cross-fades between the start- and end elements                                                              |
| `fade-in`  | Fade-in the end element coming from the start position (start element is not visible)                        |
| `fade-out` | Fade-out the start element to the end position (end element is not visible)                                  |

#### SharedElementResize

| Resize    | Description                                                                                                                                                                                                    |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `auto`    | Automatically selects the default resize behavior. For images this will perform the best possible transition based on the `resizeMode` of the image. For other kinds of views, this will default to `stretch`. |
| `stretch` | Stretches the element to the same shape and size as the other element. If the aspect-ratio of the content differs, you may see stretching. In that case consider the `clip` or `none` resize options.          |
| `clip`    | Do not resize, but clip the content to the size of the other content. This option is for instance useful in combination with `<Text>` components, where you want to reveal more text.                          |
| `none`    | Do not resize the content. When combined with `fade`, this creates a plain cross-fade effect without any resizing or clipping.                                                                                 |

#### SharedElementAlign

`auto`, `left-top`, `left-center`, `left-bottom`, `right-top`, `right-center`, `right-bottom`, `center-top`, `center-center`, `center-bottom`

When `auto` is selected, the default alignment strategy is used, which is `center-center`.

## Example app

A working verification harness lives at `rnse-harness` (Expo SDK 57 / RN 0.86, New
Architecture):

- **A** exercises the primitive lifecycle, repeated generations, restoration, and RN
  Animated native-driver compatibility.
- **B** exercises the deterministic native-stack coordinator with multiple elements.
- **C** is the Card Expand interaction: the container, hero, and title share one
  Reanimated clock, including drag-to-dismiss and spring close.
- **D** stress-tests virtualized/recycled endpoints, rapid requests, timeouts, and repeat
  cycles across 120 rows.
- **E** covers local/network images, text, composites, styled surfaces, resize modes,
  alignment, and clipping.
- **F** exercises native-only host detach/re-attach identity.

The harness Metro configuration deliberately resolves one copy of React, React Native,
Reanimated, the core primitive, and the navigation adapter.

## License

Shared element transition library is licensed under [The MIT License](./LICENSE.txt).

## Credits

Original library by [@IjzerenHein](https://github.com/IjzerenHein), supported by
[Expo](https://expo.dev). Upstream:
<https://github.com/IjzerenHein/react-native-shared-element>.

This fork adds New-Architecture (Fabric) support on Expo SDK 57 / React Native 0.86.
