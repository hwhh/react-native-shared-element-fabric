import { readFileSync } from "node:fs";
import { createRequire } from "node:module";

const loadCommonJs = createRequire(__filename);

const {
  FORBIDDEN_PACKAGE_PATHS,
  findForbiddenPackagePath,
} = loadCommonJs("../scripts/package-file-boundary.cjs") as {
  FORBIDDEN_PACKAGE_PATHS: readonly string[];
  findForbiddenPackagePath: (paths: Iterable<string>) => string | undefined;
};

describe("package boundary", () => {
  const packageJson = JSON.parse(readFileSync("package.json", "utf8"));

  it("publishes the scoped prerelease privately through GitHub Packages", () => {
    expect(packageJson.name).toBe("@hwhh/react-native-shared-element");
    expect(packageJson.version).toMatch(/^0\.9\.0-rc0-fabric\.\d+$/);
    expect(packageJson.publishConfig).toEqual({
      registry: "https://npm.pkg.github.com",
      access: "restricted",
    });
  });

  it("keeps Reanimated optional and isolated to its subpath", () => {
    const rootSource = readFileSync("src/index.tsx", "utf8");
    const reanimatedSource = readFileSync("src/reanimated.tsx", "utf8");
    expect(rootSource).not.toContain("reanimated");
    expect(reanimatedSource).toContain("./RNSharedElementTransitionView");
    expect(reanimatedSource).not.toContain(
      "./specs/RNSharedElementTransitionNativeComponent"
    );
    expect(packageJson.exports["./reanimated"]).toBeDefined();
    expect(
      packageJson.peerDependenciesMeta["react-native-reanimated"].optional
    ).toBe(true);
  });

  it("ships compiled Node exports while retaining source for Metro codegen", () => {
    expect(packageJson.main).toBe("build/index.js");
    expect(packageJson.types).toBe("build/index.d.ts");
    expect(packageJson["react-native"]).toBe("src/index.tsx");
  });

  it("publishes only the validated Fabric platform boundary", () => {
    expect(packageJson.files).toEqual([
      "src/",
      "build/",
      "docs/",
      "ios/",
      "RNSharedElement.podspec",
      "android/build.gradle",
      "android/src/main/**/*",
      "android/src/newarch/**/*",
    ]);
  });

  it("rejects generated, test, and editor-only package paths", () => {
    expect(FORBIDDEN_PACKAGE_PATHS).toEqual([
      "android/build/",
      "android/src/test/",
      "android/.project",
      "android/.settings/",
      "build/src/",
    ]);

    for (const path of [
      "android/build/generated/source/codegen/schema.json",
      "android/src/test/java/GeometryTest.java",
      "android/.project",
      "android/.settings/org.eclipse.buildship.core.prefs",
      "build/src/index.js",
    ]) {
      expect(findForbiddenPackagePath(["build/index.js", path])).toBe(path);
    }

    expect(
      findForbiddenPackagePath([
        "android/build.gradle",
        "android/src/main/AndroidManifest.xml",
        "build/index.js",
      ])
    ).toBeUndefined();
  });
});
