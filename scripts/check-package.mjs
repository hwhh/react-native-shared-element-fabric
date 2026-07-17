import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import packageFileBoundary from "./package-file-boundary.cjs";

const { findForbiddenPackagePath } = packageFileBoundary;

const packageJson = JSON.parse(readFileSync("package.json", "utf8"));
const exportedFiles = [
  packageJson.exports?.["."]?.default,
  packageJson.exports?.["."]?.types,
  packageJson.exports?.["./reanimated"]?.default,
  packageJson.exports?.["./reanimated"]?.types,
].map((path) => path?.replace(/^\.\//, ""));

for (const path of exportedFiles) {
  if (!path || !existsSync(path)) {
    throw new Error(`Package export does not exist: ${String(path)}`);
  }
}

const npmCache = mkdtempSync(join(tmpdir(), "rn-shared-element-npm-"));
let npmOutput;
try {
  npmOutput = execFileSync(
    "npm",
    ["pack", "--dry-run", "--json", "--ignore-scripts"],
    {
      encoding: "utf8",
      env: { ...process.env, npm_config_cache: npmCache },
    }
  );
} finally {
  rmSync(npmCache, { recursive: true, force: true });
}
const npmFiles = new Set(
  JSON.parse(npmOutput)[0].files.map((file) => file.path)
);

const yarnOutput = execFileSync(
  "yarn",
  ["pack", "--dry-run", "--json"],
  { encoding: "utf8" }
);
const yarnFiles = new Set(
  yarnOutput
    .trim()
    .split("\n")
    .map((line) => JSON.parse(line).location)
    .filter(Boolean)
);

const required = [
  ...exportedFiles,
  "src/specs/RNSharedElementTransitionNativeComponent.ts",
  "src/specs/RNSharedElementHostNativeComponent.ts",
  "src/specs/NativeRNSharedElementTransitionModule.ts",
  "docs/SUPPORT_MATRIX.md",
  "RNSharedElement.podspec",
  "ios/RNSharedElementHostComponentView.mm",
  "ios/RNSharedElementTransitionComponentView.mm",
  "android/build.gradle",
  "android/src/main/AndroidManifest.xml",
  "android/src/main/java/com/ijzerenhein/sharedelement/RNSharedElementPackage.java",
  "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementHostManager.java",
  "android/src/newarch/java/com/ijzerenhein/sharedelement/RNSharedElementTransitionManager.java",
];

for (const [packer, files] of [
  ["npm", npmFiles],
  ["Yarn", yarnFiles],
]) {
  const forbiddenFile = findForbiddenPackagePath(files);

  if (forbiddenFile) {
    throw new Error(
      `${packer} package tarball contains forbidden path: ${forbiddenFile}`
    );
  }

  for (const path of required) {
    if (!files.has(path)) {
      throw new Error(`${packer} package tarball is missing: ${path}`);
    }
  }
}
