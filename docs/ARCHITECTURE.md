# Architecture

This package is a Fabric shared-element primitive, not a navigator. Its design is
organized around one rule: the subsystem that owns a value is also responsible
for keeping that value coherent for the whole transition.

## Responsibility boundary

| Responsibility                            | Owner                                       | Reason                                                                                                           |
| ----------------------------------------- | ------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| Mounted endpoint identity                 | Native Fabric host                          | Only the mount pipeline can distinguish a current view from a recycled React tag.                                |
| Layout, visible bounds, ancestor clipping | Native                                      | JS measurements are asynchronous and can describe different commits.                                             |
| Immutable content and style capture       | Native                                      | Capture must be atomic with endpoint visibility and must never traverse React views per frame.                   |
| Render planes and endpoint visibility     | Native                                      | Pixels, chrome, masks, and source restoration must change as one native transaction.                             |
| Session lifecycle                         | Coordinator through native lifecycle events | Navigation must wait for capture and restoration rather than infer them from elapsed time.                       |
| Animation progress                        | Driver adapter                              | RN Animated preserves the primitive API; Reanimated supplies the native-stack coordinator's one UI-thread clock. |
| Navigation action and route state         | Host application                            | The primitive remains navigator-neutral and does not depend on private navigator state.                          |

Reanimated is intentionally not used for measurement, screenshots, clipping, or
content rendering. Moving those jobs into worklets would duplicate native state
and still require asynchronous access to mounted platform views. Conversely, the
native renderer does not own route timing: a coordinator may drive it with any
monotonic native-backed progress source.

## Endpoint identity

`SharedElement` mounts a transparent Fabric host. Once the host has a valid
Fabric identity it publishes:

```text
(surfaceId, reactTag, mountGeneration)
```

The generation belongs to that native host lifetime, not to its window attachment.
A temporary native-only detach publishes the all-zero unavailable sentinel without
unregistering the host or releasing its visibility leases; re-attachment republishes
the same tuple after the Fabric mount batch. Disposal, native host recycling, or a
real surface/tag change unregisters the tuple and receives a fresh generation. A
transition resolves and revalidates the complete tuple before capture; it never falls
through to a newer mount with the same tag.

`nodeFromRef` is retained as the upstream compatibility path, primarily for
stable scene ancestors. Because an arbitrary React ref has no host registration,
that path has tag-only identity. New endpoint code should use `SharedElement`.

## Capture pipeline

Each endpoint produces immutable geometry/style descriptors before motion begins:

1. resolve and revalidate the exact mounted source;
2. capture layout, transforms, visible ancestor intersection, and native style;
3. when content is required, select a native image descriptor if intrinsic image
   geometry is available, otherwise rasterize the static subtree once;
4. acquire a reference-counted visibility lease only after style and any content
   required by the animation exist;
5. publish lifecycle readiness for that exact session and endpoint tuple.

MOVE requires content from exactly one configured endpoint: `moveContent`'s preferred
endpoint when present, otherwise the sole available endpoint. Its other endpoint is a
geometry/style descriptor only, becomes ready and concealed as soon as style and ancestor
geometry are stable, and never starts an image/subtree capture. Fade, fade-in, and fade-out
retain the full two-endpoint capture contract because their render planes need both pixel
descriptors.

The frame loop reads only immutable descriptors and reusable geometry objects.
It does not walk the live hierarchy, decode images, allocate bitmaps, move native
children, or call back into JavaScript.

A coordinator can mark a fixed-geometry scene endpoint with
`captureMode="hierarchy"`. iOS retains a lightweight UIKit replicant for
ordinary native views. Fabric roots skip that unreliable path and capture the
committed presentation hierarchy once, after the coordinator's foreground and
surface barriers. An incomplete hierarchy draw falls back to the model layer,
which remains nonblank but cannot preserve render-server-only effects. Android
forces one full baked view capture. Every pending consumer owns an independent
capture. This mode intentionally includes root chrome and is reserved for scene
backdrops; semantic moving elements continue through the ordinary image/style
pipeline.

`captureMode="chrome"` is the complementary surface policy. Measurement and
style capture still resolve the endpoint child, but immutable content is an
empty per-consumer descriptor: iOS owns a fresh empty snapshot view and Android
owns bitmap-free content with the endpoint dimensions. The renderer therefore
draws only its interpolated background, border, radius, opacity, and shadow
planes. Visibility ownership does not change with capture policy—the
`SharedElement` host subtree is leased invisible—so a hierarchy backdrop shows
through the clean source hole while independent semantic endpoints animate
above it. Capture mode is part of node/cache identity on both native platforms;
default, hierarchy, and chrome requests for the same mounted host never share
content. Concurrent chrome requests also receive independent descriptors.

On iOS, a visibility lease preserves both the host's declarative hidden state
and requested layer opacity. Lease writes run inside disabled Core Animation
transactions and force both hidden and zero opacity while active. The explicit
zero opacity is important for nested Fabric hosts: model-layer hierarchy
captures cannot reliably infer descendant exclusion from `UIView.hidden`
alone. Style re-capture still reports the pre-lease opacity, including the
legacy arbitrary-view fallback.

Semantic raster captures preserve native scale up to 4,194,304 ARGB pixels
(16 MiB) per endpoint, then sample down to that fixed budget. Explicit hierarchy
backdrops default to 2,097,152 pixels (8 MiB) because they are fixed-geometry
scenes that are never magnified; callers can request a lower ceiling or restore
the hard cap with `hierarchyCapturePixelBudget`. This prevents an oversized
custom view from causing unbounded memory growth while retaining pixel density
where a semantic element can grow during flight. Dynamic compositor content
such as video, maps, GL, and `SurfaceView` is outside the live-content contract.

## Rendering model

Both platforms keep one stable surface hierarchy per transition:

```text
shadow plane
  background/chrome plane
  clipped content
    source pixels
    destination pixels
  foreground border plane
```

Geometry, corner masks, colors, border, shadow, and opacity are interpolated into
those reusable planes. Transparent endpoints use complementary alpha. The
keep-bottom-opaque photo dissolve is enabled only when both image descriptors
prove they are opaque and both evaluated pixel planes cover the same region. A
bitmap that already contains inseparable custom chrome suppresses the corresponding
native chrome weight so it is never drawn twice.

MOVE keeps geometry and pixel ownership orthogonal. Geometry and interpolated style
always evaluate START -> END from the shared progress value. `moveContent` chooses which
immutable endpoint descriptor owns the single pixel plane: START by default for upstream
compatibility, or END for a reverse flight whose detail pixels were refreshed. The native
renderer also derives chrome ownership from that same selection. It never infers direction
from progress deltas, so interrupted and interactive motion cannot change pixels mid-flight.
Only that selected endpoint is asked to capture pixels; the opposite endpoint contributes
layout, clipping, ancestor, and style data without paying for a bitmap or hierarchy clone.

The source clone becomes visible as soon as source capture completes and remains
visible while a late destination is being captured. Native endpoints are hidden
with leases, not a remembered global boolean, so concurrent ownership restores
the host's latest requested visibility exactly once.

`concealStart` and `concealEnd` are independent per-transition lease policies. Both
default to true. Setting either false leaves that real endpoint visible while its
captured plane still renders; neither changes capture, geometry, readiness, or retained
descriptor ownership. This is reserved for persistent gesture-owning or scene-root hosts
that must remain live beneath independently captured transition planes.

## Session protocol

A coordinated session is atomic across all of its elements:

1. mount every native transition with one fresh positive `transitionId`;
2. wait for every `start-ready` event;
3. dispatch the single claimed navigation callback;
4. bind generation-matched destinations and wait for every `ready` event;
5. drive every transition with the same progress value;
6. set every transition inactive together while keeping its native view mounted;
7. wait for every `restored` event before unmounting or accepting another request.

`retainCapture` is an opt-in extension to step 6 for an interactive reverse. Native keeps
only a fully-ready capture dormant after restoring the real endpoints. Reactivation must
reuse the same `transitionId` and concrete endpoint identities. START always keeps its
pinned immutable descriptor, even when native-stack leaves its host attached. END is also
reused by default; `refreshRetainedEnd` opts an attached END into recapture, while a
detached END remains retained. The renderer stays hidden until any requested END refresh
is ready. For reverse MOVE, the coordinator selects `moveContent="end"` and drives the
unchanged progress value toward zero; no endpoint swap is required. Identity replacement,
capture failure, or disabling retention releases the
dormant capture. Retention lifetime and concurrency limits remain coordinator policy
rather than a process-wide native cache.

A completed START-owned opening is deliberately not proof that an interactive reverse is
capture-ready: selected-only MOVE has not captured END pixels. A coordinator that needs an
instant reverse must first prearm the dormant transition while the detail endpoint remains
attached. It reactivates the same identity at progress 1 with `moveContent="end"` and
`refreshRetainedEnd`, waits for every native `ready`, deactivates every plane, waits for
every `restored`, and only then publishes its return capsule as capture-ready. The policy
change itself arms an END capture when none exists; the explicit refresh also invalidates
an older END descriptor when one does exist. A later gesture may reactivate that proven
capsule with `refreshRetainedEnd=false` and drive progress immediately. Driving progress
before this barrier is invalid: native correctly withholds the renderer until END is ready,
which would make the visual appear late at an already-advanced progress value.

Capture failure, endpoint replacement, and bounded deadlines move the session to
restoration. Events whose session or endpoint tuple no longer matches are
ignored. Navigation callbacks are claimed before invocation, so errors and late
events cannot double-dispatch an action.

On Android, lifecycle payloads are captured as immutable scalar snapshots and
drained in FIFO order after the Fabric mount transaction. Teardown cancels that
named drain before the native event emitter is disposed.

React Activity may disconnect effects and refs without destroying their native
hosts. The JS endpoint wrapper retains the last exact registration across that
temporary null and republishes it only if the identical host ref reconnects; a
replacement ref must publish a new native generation before it is eligible.

## Navigation adapters

The root API uses React Native Animated to preserve upstream primitive parity.
`/reanimated` is a thin prop adapter over the same native view and contains no
second renderer.

The companion native-stack coordinator uses one Reanimated shared value because
native-stack does not expose interactive transition progress. Coordinated routes
therefore disable the competing native-stack animation and back gesture; ordinary
and reduced-motion routes retain the application's native options. The isolated
JS-stack adapter keeps its navigator-provided interactive progress for legacy
gesture compatibility.

## Change invariants

A change is not acceptable if it introduces any of the following:

- tag-only lookup for a registered endpoint;
- live hierarchy traversal or bitmap allocation from the progress path;
- JS-thread measurement as render truth;
- more than one animation clock for a coordinated session;
- endpoint hiding before a renderable clone exists;
- restoration based only on animation completion;
- a platform-specific rendering strategy without the same public semantics and
  deterministic coverage on the other platform.

See [SUPPORT_MATRIX.md](./SUPPORT_MATRIX.md) for the qualified feature boundary
and release gate.
