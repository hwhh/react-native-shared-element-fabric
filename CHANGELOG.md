# Changelog

All notable changes to this fork are documented here. This project adheres to
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Entries below the
`0.9.0-rc0-fabric.3` heading are inherited from upstream
[react-native-shared-element](https://github.com/IjzerenHein/react-native-shared-element).

## [0.9.0-rc0-fabric.12] - 2026-08-22

### Added

- `hierarchyCapturePixelBudget` bounds explicit hierarchy snapshots per node.
  The default scene-backdrop budget is 2,097,152 pixels (8 MiB at RGBA8),
  while semantic captures keep the existing 4,194,304-pixel ceiling.

### Changed

- iOS reuses the hierarchy model-layer fallback it already rendered instead of
  drawing the full scene a third time when hierarchy replay is blank.

## [0.9.0-rc0-fabric.11] - 2026-07-31

### Fixed

- An idle retained-capture refresh no longer conceals its live endpoint at
  all. Refreshes reported END ready immediately (so the session would not pop
  concealed views), which also concealed the live view the instant the session
  reactivated — and held it for the whole refresh pulse. Measured at ~280-340ms
  per refresh, twice per screen visit once profile images decode. For that
  whole window the endpoint's pixels lived in the overlay clone, so any app UI
  overlapping a shared element (a badge drawn as a sibling of an avatar, say)
  was covered and then revealed: a visible z-order flip on a settled screen.
  Concealment is now re-armed only when motion actually begins, so a
  reactivated flight still conceals for its entire visible motion.

## [0.9.0-rc0-fabric.10] - 2026-07-31

### Fixed

- Retained-capture refreshes are visually atomic: a refresh no longer nulls the
  END capture (which tripped the whole-session readiness gate and dropped the
  untouched START endpoint's concealment for 1-2 frames — visible avatar/badge
  z-order flicker on 120Hz devices). The twin paints last-known-good pixels
  until the new capture lands in one main-thread turn; capture-timeout
  watchdogs preserved via dedicated refresh-pending flags.
- KVO image-content observers are removed from the exact observed view (stored
  weakly at add time) instead of a recomputed contentView — fixes a crash /
  use-after-free when an inner image remounts under a retained node.
- Visibility leases carry an owner token with a per-view generation; a stale
  node's release after Fabric view recycling can no longer un-hide a view
  another transition legitimately concealed.
- The hubId transition mode always forwards per-plane progress as well, so a
  JS bundle ahead of a pre-hub native binary falls back to per-plane animation
  instead of freezing.
- The hierarchy-draw blank-class cache requires two blank observations before
  poisoning, retries periodically, and un-poisons on a later successful draw.
- Flat-draw interior detection also insets for mask-based (uniform-radius)
  corner clips, and an interior-uniform verdict only discards a successful
  hierarchy draw when the model-layer fallback demonstrably captures more.

## [0.9.0-rc0-fabric.9] - 2026-07-30

### Changed

- **Android:** the transition host no longer issues a full-screen
  `invalidate()` on every animation frame. The element-sized surface view
  produces its own damage, so the full-screen hardware layer re-rasterizes
  only the moving element instead of the whole screen every frame; the host is
  invalidated only when its recorded clip state actually changes. This was the
  largest per-frame GPU cost on Android, multiplied per shared element.
- **Capture sharpness:** endpoint captures now keep 2x linear growth headroom
  (bounded by half the absolute pixel budget) so a card growing into a detail
  hero no longer flies as a blurry magnified raster that snaps sharp at
  hand-off. iOS snapshot captures supersample small endpoints; Android
  snapshot re-renders supersample and raw image sources keep decoded detail
  beyond the rendered size without ever upscaling. Hierarchy/backdrop captures
  are unchanged (they never magnify).
- **iOS:** hierarchy/backdrop captures skip the doomed
  `drawViewHierarchyInRect:` probe (and its blank-detect decode) for view
  classes that have already proven unable to replay their hierarchy — Fabric
  container hosts pay the double full-screen rasterization at most once per
  class instead of on every transition start. Multiple pending requests for
  the same hierarchy node now share a single raster instead of re-rendering
  the scene once per request.

### Fixed

- **Android:** in-flight rounded-corner clipping is now anti-aliased. Clipped
  content with rounded corners composites through an element-bounded layer
  whose outside-corner regions are punched away by an anti-aliased
  inverse-fill `DST_OUT` draw, instead of the hardware canvas's jagged
  `clipPath`; rectangular clips keep the free scissor path.

## [0.9.0-rc0-fabric.7] - 2026-07-16

### Added

- `captureMode="hierarchy"` retains one committed native-hierarchy capture per
  consumer for fixed-geometry scene backdrops.
- `captureMode="chrome"` retains endpoint geometry and interpolated surface
  chrome without descendant pixels, while preserving whole-host visibility
  leasing for clean backdrop composition.
- `concealEnd` independently controls the END visibility lease, mirroring
  `concealStart`; both preserve the default endpoint-concealment behavior.

### Fixed

- Native-stack backdrop capture no longer hides the visible scene while
  staging, and forces full-view hierarchy ownership on both platforms.
- iOS visibility leases now conceal nested Fabric hosts with transaction-free
  zero opacity while preserving their requested opacity and hidden state.
  Parent hierarchy captures therefore exclude independently moving semantic
  descendants without fading or restoring them to the wrong style.

### Changed

- MOVE now captures pixels only from its selected `moveContent` endpoint. The
  opposite endpoint supplies style and geometry readiness without paying for a
  bitmap or hierarchy capture; one-sided fallback and all fade captures retain
  their existing semantics.

## [0.9.0-rc0-fabric.6] - 2026-07-14

### Added

- Fully-ready native endpoint captures can be retained while inactive and
  reactivated with the same session identity for an interactive reverse.
- `refreshRetainedEnd` recaptures an attached destination without disturbing
  the pinned source; `concealStart` independently controls the source visibility
  lease for persistent gesture-owning hosts.
- `moveContent` explicitly selects START or END as MOVE's immutable pixel owner
  while geometry and style continue to interpolate START to END.

### Fixed

- Retained reverse MOVE can now render freshly captured detail pixels while
  travelling from destination geometry back into the source card, rather than
  stretching the opening source capture across the reverse flight.

## [0.9.0-rc0-fabric.5] - 2026-07-14

### Fixed

- Android lifecycle events now leave Fabric mount transactions through one
  immutable FIFO. Restoration acknowledgements can no longer be delivered to a
  stale event emitter or overtaken by readiness from a replacement session.
- Native teardown cancels the exact pending lifecycle drain before restoring
  endpoint visibility without emitting into a disposed view.
- The JS host wrapper now retains an exact registration across React Activity's
  temporary ref disconnect and republishes it only when the identical native
  host ref reconnects. Replacement hosts still require a fresh generation.

## [0.9.0-rc0-fabric.4] - 2026-07-13

### Fixed

- Android now defers native-only detach publication until the current Fabric
  mount batch completes. Real disposal cancels the redundant event, while
  clipped or temporarily detached hosts still publish unavailability and retain
  their exact mount generation when reattached.

## [0.9.0-rc0-fabric.3] - 2026-07-13

Modern Fabric release preserving the upstream primitive effects and public root
API: `<SharedElement>`, `<SharedElementTransition>`, and `nodeFromRef`.

### Added

- Exact window-scoped Fabric endpoint registration keyed by surface, tag, and
  mount generation. A transient detach publishes zero identity and re-attaches
  with the same generation; disposal, recycling, or a surface/tag change creates
  the next generation.
- A deterministic native lifecycle (`transitionId`, `active`, readiness, capture
  failure, and restoration) for coordinator ownership.
- An optional `/reanimated` entry point that drives the same native renderer from
  one Reanimated shared value without importing Reanimated from the root API.
- Immutable native capture descriptors for images and static composite views.

### Changed

- Native rendering uses stable shadow, chrome, source-pixel, and destination-pixel
  planes so fades do not double-render borders/backgrounds; proven-opaque
  captures retain full coverage through the dissolve.
- Endpoint visibility is reference-counted and restores the caller's desired
  alpha/hidden state after completion, interruption, detach, and recycle.
- The package boundary is React Native 0.86 Fabric, iOS 16.4+, Android API 24+,
  and C++20. Paper and the stale Windows implementation are not shipped.

### Fixed

- Recycled Fabric tags and late lifecycle callbacks cannot resolve to a newer
  mount.
- Transparent images use correct complementary crossfade composition; the opaque
  dissolve optimization requires both proven-opaque endpoints to cover the same
  evaluated pixel region.
- iOS `move` uses the same complete resize/alignment evaluator as the fade modes
  and renders the end content when the start endpoint is intentionally absent.
- iOS content capture remains retryable when Fabric resolves a source before its
  first non-zero layout instead of silently reaching the capture deadline.
- Composite captures preserve custom native drawing through a full-layer fallback
  when child-only chrome separation would be unsafe.
- Capture deadlines, request cancellation, clipping masks, and style resources are
  bounded or reused instead of allocating/traversing live views in the frame loop.
- The typed codegen sources remain available to Metro and Git-package `prepack`
  builds emit the compiled JS/type exports.

---

# [0.8.9](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.8...v0.8.9) (2023-11-17)

### Bug Fixes

- **android** [fix] Fix exception on Android when drawable is null. [(#121)](https://github.com/IjzerenHein/react-native-shared-element/pull/121) (thanks @akramloginext)

# [0.8.8](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.7...v0.8.8) (2023-01-02)

### Bug Fixes

* **android** [fix] Fix Android build error on react-native 0.66.

# [0.8.7](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.6...v0.8.7) (2022-12-23)

### Features

* [feat] Adds support for `expo-image`.

# [0.8.6](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.4...v0.8.6) (2022-12-21)

## Improvements

* **android** [chore] Updates the default kotlin version on Android to `1.6.10` and the default SDK on Android to `31`.

# [0.8.4](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.3...v0.8.4) (2022-01-24)

### Bug Fixes

* **android** [fix] Fix Android build error on react-native 0.67 and Gradle 7) [(#90)](https://github.com/IjzerenHein/react-native-shared-element/pull/90)

# [0.8.3](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.2...v0.8.3) (2021-09-27)

### Bug Fixes

* **ios** [fix] Fix ios use_frameworks build issue (React i.s.o. React-Core pod dependency) [(#81)](https://github.com/IjzerenHein/react-native-shared-element/pull/81)

# [0.8.2](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.1...v0.8.2) (2021-08-18)

### Bug Fixes

* **ios** [fix] Fix build error on react-native 0.65 (implicit conversion of Objective-C pointer type 'UIColor *' to C pointer type 'CGColorRef _Nonnull' (aka 'struct CGColor *') requires a bridged cast)

# [0.8.1](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.8.0...v0.8.1) (2021-08-16)

### Bug Fixes

* **android** Fix layout of elements that exist on only one screen (fade in/out overlapping elements) (fixes #34)

# [0.8.0](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.7.0...v0.8.0) (2021-08-13)

### Bug Fixes

* **ios** Fix exception when debugging and possible runtime instability
* **ios** Fix transitions for views that have no window (new react-native-screens versions)
* **ios** Fix layout issues for transitions that use scaling (e.g. ScaleFromCenter react-navigation)
* **android** Fix layout position when non translucent status-bar is used
* **android** Fix layout issues for transitions that use scaling (e.g. react-navigation on Android 10 or higher)
* **android** Fix clipping of elements in transitions
* **android** Fix fade-in of end-elements
* **android** Fix fade-in of elements when other element doesn’t exist
* **android** Fix deprecated API warning

## Improvements

* **android** Remove build warnings
* **android** Update build.gradle to latest config

# [0.7.0](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.6.1...v0.7.0) (2020-04-19)

### Features

* **ios** Add support different border-radii per corner

### Bug Fixes

* **ios** Fix transforms applied by parent-navigator (MaterialTopTabNavigator issue)

## [0.6.1](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.6.0...v0.6.1) (2020-03-30)

### Bug Fixes

* **android** Fix `onMeasureNode` layout position when content translated


# [0.6.0](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.6...v0.6.0-alpha0) (2020-03-29)

### Bug Fixes

* **js** Fix SharedElementProp type-definition (thanks @evanc)
* **ios** Fix element position when scene is translated
* **android** Fix element position when scene is translated
* **android** Fix clipping for translation transforms

## Improvements

* Updated internal tooling
* Added new `test-app` using TypeScript (wip)


## [0.5.6](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.5...v0.5.6) (2020-02-09)


### Bug Fixes

* **ios:** Fix old content/style used when starting a new transition before a previous transition has ended ([64d8597](https://github.com/IjzerenHein/react-native-shared-element/commit/64d8597057609b668eff1dbbd627426a24def82b))



## [0.5.5](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.4...v0.5.5) (2020-01-07)


### Bug Fixes

* **ios:** fixed exception when rendering an empty ([af63cc0](https://github.com/IjzerenHein/react-native-shared-element/commit/af63cc0f0db7ab763ec0500409b90495b0d45b75))



## [0.5.4](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.3...v0.5.4) (2020-01-07)


### Bug Fixes

* **ios:** fixed border/background anim on >= RN60 ([17ef283](https://github.com/IjzerenHein/react-native-shared-element/commit/17ef2836a81848296a885d8085dbbc57b01bed78))
* **ios:** fixed image stretching/detection on RN60 ([8571cc5](https://github.com/IjzerenHein/react-native-shared-element/commit/8571cc5e981f8254992e9331a475eedff5ad594f))
* **ios:** fixed several ios code warnings ([117abcd](https://github.com/IjzerenHein/react-native-shared-element/commit/117abcda1f8b3d24b642aa1f55aa989add4b9166))
* **ios:** fixed transition hickup when using borderWidth ([ca0628c](https://github.com/IjzerenHein/react-native-shared-element/commit/ca0628c8ee5d50385f3903574626f7ce31677104))



## [0.5.3](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.2...v0.5.3) (2019-12-07)


### Bug Fixes

* **android:** fixed FastImage/ImageBackground animation for borderWidth > 0 ([2f5c48d](https://github.com/IjzerenHein/react-native-shared-element/commit/2f5c48d87bbf474a48296a282446a10481ab24ef))



## [0.5.2](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.1...v0.5.2) (2019-11-13)


### Bug Fixes

* **ios:** fixed <ImageBackground> transitions on iOS with RN >= 0.60 ([5b6b856](https://github.com/IjzerenHein/react-native-shared-element/commit/5b6b856ccfae07b9f9bfa6c3a1030ce8aa5d4641))
* fixed crash with Animated.Image animated.Value transforms/opacity ([0ee7970](https://github.com/IjzerenHein/react-native-shared-element/commit/0ee7970c7b90ae6d2e89b80830fe3070d35b5067))
* **ios:** fixed image border-radius/opacity/stretch on RN >= 0.60 ([ad66f87](https://github.com/IjzerenHein/react-native-shared-element/commit/ad66f87dbde550fc3dfa2dda7b35075032138c2c))


### Features

* added flow-typings ([ab792c7](https://github.com/IjzerenHein/react-native-shared-element/commit/ab792c7bccf2c19294e74848b7b678889b8a004b))



## [0.5.1](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.5.0...v0.5.1) (2019-09-06)


## Improvements

* **android:** updated internal Package and ViewManager init so it's easier to integrate into Expo


# [0.5.0](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.4.3...v0.5.0) (2019-09-04)


### Bug Fixes

* **android:** disabled any transitions when element is fully clipped ([e02c700](https://github.com/IjzerenHein/react-native-shared-element/commit/e02c700))
* **android:** fixed internal style fetch when element was unmounted ([fd1a772](https://github.com/IjzerenHein/react-native-shared-element/commit/fd1a772))
* **android:** fixed pixel rounding in transitions ([a97acd9](https://github.com/IjzerenHein/react-native-shared-element/commit/a97acd9))
* **android:** fixed source-element sometimes briefly visible ([9785ae4](https://github.com/IjzerenHein/react-native-shared-element/commit/9785ae4))
* **android:** fixed support.v4 build error and RTL detection ([9c374e9](https://github.com/IjzerenHein/react-native-shared-element/commit/9c374e9))
* **android:** fixed text context sometimes not visible (clipped) ([d6e1445](https://github.com/IjzerenHein/react-native-shared-element/commit/d6e1445))
* **android:** fixed transition when element was scaled ([ee27709](https://github.com/IjzerenHein/react-native-shared-element/commit/ee27709))
* **android:** fixed transition when end-element was fetched first ([92a999c](https://github.com/IjzerenHein/react-native-shared-element/commit/92a999c))
* **android:** fixed transition when start element is fully clipped ([86f2810](https://github.com/IjzerenHein/react-native-shared-element/commit/86f2810))
* **ios:** fixed color interpolation when one was fully transparent ([f0d1dee](https://github.com/IjzerenHein/react-native-shared-element/commit/f0d1dee))


### Features

* added support for `fade-in` and `fade-out` animation types ([c2fd9b6](https://github.com/IjzerenHein/react-native-shared-element/commit/c2fd9b6))
* **android:** added support for `onMeasure` and `debug` props ([3039dff](https://github.com/IjzerenHein/react-native-shared-element/commit/3039dff))



## [0.4.3](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.4.2...v0.4.3) (2019-09-02)


### Bug Fixes

* **ios:** fixed homepage missing from podfile ([e1649bd](https://github.com/IjzerenHein/react-native-shared-element/commit/e1649bd))



## [0.4.2](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.4.1...v0.4.2) (2019-08-30)


### Bug Fixes

* fixed react-navigation demo due to API changes in the binding ([9204d39](https://github.com/IjzerenHein/react-native-shared-element/commit/9204d39))
* **android:** fixed transition not visible when app was too busy ([f7d5f56](https://github.com/IjzerenHein/react-native-shared-element/commit/f7d5f56))



## [0.4.1](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.4.0...v0.4.1) (2019-08-29)


### Bug Fixes

* **android:** fixed occasional incorrect view measure for FastImage ([ec32eb2](https://github.com/IjzerenHein/react-native-shared-element/commit/ec32eb2))



# [0.4.0](https://github.com/IjzerenHein/react-native-shared-element/compare/v0.3.0...v0.4.0) (2019-08-28)


### Initial release
