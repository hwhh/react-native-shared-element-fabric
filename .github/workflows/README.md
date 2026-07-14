# CI workflows

`ci.yml` is the blocking package contract for the Fabric core. It installs with
the repository-pinned Yarn version and runs `yarn verify`, covering TypeScript,
ESLint, Jest, compiled exports, React Native 0.86 codegen, and package contents.
The platform-neutral iOS source contracts run on every host. The same gate also
compiles and executes the pure CoreGraphics/Foundation native tests on Darwin.

`publish.yml` runs the same immutable install and complete verification gate for
version tags such as `v0.9.0-rc0-fabric.3`. It rejects stable or mismatched tags,
then publishes the scoped package privately to GitHub Packages with the
repository's short-lived `GITHUB_TOKEN` and the `prerelease` npm tag.

Native rendering is qualified in the sibling Expo SDK 57 harness on fresh,
explicit iOS and Android runtimes. It is intentionally not represented here as
a non-blocking or stale-example job: native CI should be added only when that
harness is available to this repository and failures can block the change.
