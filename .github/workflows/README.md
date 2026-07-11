# CI workflows

## `ci.yml`

Continuous integration for this New-Architecture (Fabric) fork of
**react-native-shared-element** (the native primitive, this repo) and its
companion binding **react-navigation-shared-element** (the JS React Navigation
v7/v8 stack binding).

### Jobs

| Job       | Runner         | Strictness            | What it does |
|-----------|----------------|-----------------------|--------------|
| `js`      | `ubuntu-latest`| **strict — must pass**| `expo-module typecheck` (`tsc --noEmit`) + `expo-module lint --max-warnings=0` of `src`, once per library. |
| `ios`     | `macos-latest` | best-effort (`continue-on-error`) | `pod install` (with `LANG=en_US.UTF-8`) + `xcodebuild` of each example on the New Architecture. |
| `android` | `ubuntu-latest`| best-effort (`continue-on-error`) | `gradle assembleDebug -PnewArchEnabled=true` of each example. |

Pinned toolchain: **Node 22**, **JDK 21 (Temurin)**. Yarn comes from Corepack
(the libs use Yarn Berry with `nodeLinker: node-modules`).

The native jobs are intentionally allowed to fail: the in-repo `example/`
projects still need to be re-wired to the RN 0.86 / New-Arch harness (they
currently pin older RN). They are here so the build path is exercised and so
they turn green for free once the examples are updated. The **`js` gate is the
real contract** and blocks merges.

### Two repos, one workflow

The primitive and the binding live in **separate GitHub repos**. This workflow
lives in the primitive repo and pulls the companion binding in via
`actions/checkout` so both libraries are typechecked/linted on every run.

Point CI at your fork by setting Actions **variables** (Settings → Secrets and
variables → Actions → Variables):

- `RNAV_REPO` — `owner/name` of the companion binding repo
  (default: `IjzerenHein/react-navigation-shared-element`).
- `RNAV_REF` — optional branch/tag/sha of the companion (default: its default branch).

If instead you keep both libraries in a single monorepo, drop the companion
`checkout` steps and change each matrix `path` / `example_dir` to the in-repo
folder (e.g. `libs/rn-shared-element`, `libs/rnav-shared-element`).

> Note: GitHub only activates workflows found in `.github/workflows/` at the
> **repository root**. This file is valid as-is when `rn-shared-element` is the
> repo root. In a combined monorepo, move it to the superproject's
> `.github/workflows/`.

### New Architecture notes baked into the jobs

- **iOS** — C++20 + iOS 15.1 min are set by the podspec; `pod install` runs with
  `RCT_NEW_ARCH_ENABLED=1` and `LANG=en_US.UTF-8` (CocoaPods needs a UTF-8 locale).
- **Android** — `./gradlew assembleDebug -PnewArchEnabled=true`.
- **Expo examples** — New Arch is the default on Expo SDK 52+/RN 0.76+;
  `expo prebuild` only runs when the example ships no native folder.
