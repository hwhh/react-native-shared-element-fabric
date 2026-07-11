# CI workflows

`ci.yml` is the blocking package contract for the Fabric core. It installs with
the repository-pinned Yarn version and runs `yarn verify`, covering TypeScript,
ESLint, Jest, compiled exports, React Native 0.86 codegen, and package contents.

Native rendering is qualified in the sibling Expo SDK 57 harness on fresh,
explicit iOS and Android runtimes. It is intentionally not represented here as
a non-blocking or stale-example job: native CI should be added only when that
harness is available to this repository and failures can block the change.
