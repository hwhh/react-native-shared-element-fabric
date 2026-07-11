# react-native-shared-element <!-- omit in toc -->

Native shared element transition _"primitives"_ for react-native 💫

> **New Architecture (Fabric) fork.** This is a maintained fork of
> [react-native-shared-element](https://github.com/IjzerenHein/react-native-shared-element)
> targeting **Expo SDK 57 / React Native 0.86**. The native primitive preserves
> the upstream animation, resize, alignment, clipping, and measurement API. The
> Fabric port is being qualified on both iOS and Android; see the verification
> commands below for the executable package contract.

This library in itself is not a Navigation- or Router library. Instead, it provides a set of comprehensive full native building blocks for performing shared element transitions in Router- or Transition libraries. If you are looking for the React Navigation binding, use the companion package [`react-navigation-shared-element`](../rnav-shared-element).

## Index <!-- omit in toc -->

- [New Architecture (Fabric) support](#new-architecture-fabric-support)
  - [Requirements](#requirements)
  - [Installation](#installation)
  - [Codegen & autolinking](#codegen--autolinking)
  - [The `"react-native"` package field must point to `src`](#the-react-native-package-field-must-point-to-src)
  - [Migrating to the new architecture](#migrating-to-the-new-architecture)
- [What changed in this fork](#what-changed-in-this-fork)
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

This fork targets the New Architecture. The native `SharedElementTransition` view is a
Fabric component view (iOS `RCTViewComponentView` subclass, Android Fabric `ViewManager`)
generated from a codegen spec, so it participates in Fabric's synchronous mount pipeline
rather than the legacy paper renderer.

The old architecture still compiles behind `#ifdef RCT_NEW_ARCH_ENABLED`, but **the old
architecture is unsupported on RN 0.86** (upstream RN removed it). Treat New-Arch as a
hard requirement.

### Requirements

| Requirement       | Value                                                                 |
| ----------------- | --------------------------------------------------------------------- |
| Architecture      | New Architecture (Fabric) — required                                  |
| React Native      | 0.86 (validated on Expo SDK 57)                                       |
| iOS               | Deployment target **16.4** minimum                                    |
| C++               | **C++20** (`CLANG_CXX_LANGUAGE_STANDARD = c++20`) — pulled in by the React renderer headers |
| Peer dependencies | `react`, `react-native`                                               |

### Installation

```bash
yarn add react-native-shared-element
# or
npm install react-native-shared-element
```

iOS — install the pod (autolinked):

```bash
cd ios && pod install
```

There is no manual linking step. The podspec calls `install_modules_dependencies`, which
wires up React-RCTFabric, ReactCommon, React-Codegen, folly, the codegen build phase and
the `-DRCT_NEW_ARCH_ENABLED` flag. On older RN versions without that helper it falls back
to `React-Core`.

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
        "RNSharedElementTransition": "RNSharedElementTransitionComponentView"
      }
    }
  }
}
```

RN codegen reads the TypeScript spec in `src/specs` and generates the native Fabric
interfaces (`RNSharedElementSpec`) at build time. Autolinking then registers the component,
so no additional configuration is needed in the host app.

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
3. **No JS changes required** — `<SharedElement>`, `<SharedElementTransition>` and
   `nodeFromRef` keep the exact same signatures.
4. **`react-native reset-cache` / clean pods.** Reinstall pods so the codegen build phase
   regenerates `RNSharedElementSpec`.
5. **Android JS stack: use a transform-free card interpolator** (see below). The default
   slide interpolator animates a `transform`, which trips RN 0.86's synchronous-mount
   transform assertion.

If you use the React Navigation binding, see
[`react-navigation-shared-element`](../rnav-shared-element) for the stack-level migration
notes.

## What changed in this fork

- **Fabric component view.** `RNSharedElementTransition` is now a New-Architecture Fabric
  view (iOS `.mm` component view + Android Fabric ViewManager) generated from the
  `RNSharedElementSpec` codegen spec, replacing the legacy paper view manager.
- **iOS source-view resolution under Fabric.** Source views are resolved by `UIView.tag`
  as stamped by `RCTComponentViewRegistry`, because under bridgeless `RCTBridgeProxy`
  exposes no surface presenter. The native transition view must be given
  `style={StyleSheet.absoluteFill}` or Fabric sizes it `0×0`.
- **Build settings.** iOS min deployment target raised to **15.1**; C++ standard set to
  **C++20** to match the React renderer headers.
- **Old-arch compiles but is unsupported.** The native code is guarded by
  `#ifdef RCT_NEW_ARCH_ENABLED`; on RN 0.86 the old architecture no longer exists, so
  New-Arch is required.
- **Android transform-free interpolator requirement (consumers).** The classic slide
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

- **Public API unchanged.** `<SharedElement>`, `<SharedElementTransition>` and
  `nodeFromRef` are identical to upstream.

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
} from 'react-native-shared-element';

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
- Monitor the `position` prop and render the shared element transition accordingly
- Upon unmount, unhide the original elements

You typically do not use this component directly, but instead use a Router or Transition-engine which provides a higher-level API. For a ready-made React Navigation binding, use [`react-navigation-shared-element`](../rnav-shared-element).

### Reanimated 4 progress

Reanimated is an optional progress driver, not a second shared-element renderer.
Import it from the explicit subpath so applications that do not install Reanimated
can continue using the root package:

```tsx
import { useSharedValue } from "react-native-reanimated";
import { ReanimatedSharedElementTransition } from "react-native-shared-element/reanimated";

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

| Property        | Type       | Description                                                                          |
| --------------- | ---------- | ------------------------------------------------------------------------------------ |
| `children`      | `element`  | A single child component, which must map to a real view in the native view hierarchy |
| `onNode`        | `function` | Event handler that sets or unsets the node-handle                                    |
| `View props...` |            | Other props supported by View                                                        |

`nodeFromRef(ref)` returns a `SharedElementNode` handle for an arbitrary view ref, used to
supply the `ancestor` for a start/end node.

### SharedElementTransition

The `<SharedElementTransition>` component executes a shared element transition natively. It natively performs the following tasks: measure, clone, hide, animate and unhide, to achieve the best results.

> **Fabric note:** give this component `style={StyleSheet.absoluteFill}` (or an explicit
> size). Under Fabric it is measured by the layout system and will otherwise render at
> `0×0`.

#### Props

| Property    | Type                                                       | Description                                                                                                |
| ----------- | ---------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| `start`     | `{ node: SharedElementNode, ancestor: SharedElementNode }` | Start node- and ancestor                                                                                   |
| `end`       | `{ node: SharedElementNode, ancestor: SharedElementNode }` | End node- and ancestor                                                                                     |
| `position`  | `number` \| `Animated.Value`                               | Interpolated position (0..1), between the start- and end nodes                                             |
| `animation` | [SharedElementAnimation](#sharedelementanimation)          | Type of animation, e.g. move start element or cross-fade between start- and end elements (default = `move`) |
| `resize`    | [SharedElementResize](#sharedelementresize)                | Resize behavior (default = `auto`)                                                                         |
| `align`     | [SharedElementAlign](#sharedelementalign)                  | Alignment behavior (default = `auto`)                                                                      |
| `debug`     | `boolean`                                                  | Renders debug overlays for diagnosing measuring and animations                                             |
| `onMeasure` | `function`                                                 | Event handler that is called when nodes have been measured and snapshotted                                 |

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

| Animation  | Description                                                                           |
| ---------- | ------------------------------------------------------------------------------------- |
| `move`     | Moves the start element to the end position                                           |
| `fade`     | Cross-fades between the start- and end elements                                       |
| `fade-in`  | Fade-in the end element coming from the start position (start element is not visible) |
| `fade-out` | Fade-out the start element to the end position (end element is not visible)           |

#### SharedElementResize

| Resize    | Description                                                                                                                                                                                                    |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `auto`    | Automatically selects the default resize behavior. For images this will perform the best possible transition based on the `resizeMode` of the image. For other kinds of views, this will default to `stretch`. |
| `stretch` | Stretches the element to the same shape and size as the other element. If the aspect-ratio of the content differs, you may see stretching. In that case consider the `clip` or `none` resize options.          |
| `clip`    | Do not resize, but clip the content to the size of the other content. This option is for instance useful in combination with `<Text>` components, where you want to reveal more text.                          |
| `none`    | Do not resize the content. When combined with `fade`, this creates a plain cross-fade effect without any resizing or clipping.                                                                                 |

#### SharedElementAlign

`auto`, `left-center`, `left-top`, `left-right`, `right-center`, `right-top`, `right-right`, `center-top`, `center-center`, `center-bottom`

When `auto` is selected, the default alignment strategy is used, which is `center-center`.

## Example app

A working example / harness lives at `rnse-harness` (Expo SDK 57 / RN 0.86, New
Architecture). Its `App.tsx` has an A/B toggle:

- **Screen A** drives the primitive directly with `Animated` (`<SharedElementTransition>`
  interpolated by an `Animated.Value`).
- **Screen B** is a list → detail `createSharedElementStackNavigator` that flies a tile +
  title, using the React Navigation binding.

Notes from the harness worth copying into your own app: the Metro config dedups the
`react`, `react-native`, `react-native-shared-element` and navigation singletons, and
`index.js` imports `react-native-gesture-handler` first.

## License

Shared element transition library is licensed under [The MIT License](./LICENSE.txt).

## Credits

Original library by [@IjzerenHein](https://github.com/IjzerenHein), supported by
[Expo](https://expo.dev). Upstream:
<https://github.com/IjzerenHein/react-native-shared-element>.

This fork adds New-Architecture (Fabric) support on Expo SDK 57 / React Native 0.86.
