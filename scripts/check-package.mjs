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
let output;
try {
  output = execFileSync(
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
const packed = JSON.parse(output)[0];
const files = new Set(packed.files.map((file) => file.path));
const forbiddenFile = findForbiddenPackagePath(files);

if (forbiddenFile) {
  throw new Error(`Package tarball contains forbidden path: ${forbiddenFile}`);
}

const required = [
  ...exportedFiles,
  "src/specs/RNSharedElementTransitionNativeComponent.ts",
  "src/specs/RNSharedElementHostNativeComponent.ts",
  "src/specs/NativeRNSharedElementTransitionModule.ts",
  "docs/SUPPORT_MATRIX.md",
  "RNSharedElement.podspec",
  "android/build.gradle",
];

for (const path of required) {
  if (!files.has(path)) {
    throw new Error(`Package tarball is missing: ${path}`);
  }
}
