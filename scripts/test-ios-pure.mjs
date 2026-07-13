import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

if (process.platform !== "darwin") {
  console.log("Skipping pure iOS native tests: Darwin toolchain required");
  process.exit(0);
}

const output = mkdtempSync(join(tmpdir(), "rnse-ios-pure-"));

function compileAndRun(name, args) {
  const binary = join(output, name);
  execFileSync("xcrun", ["clang", ...args, "-o", binary], {
    stdio: "inherit",
  });
  execFileSync(binary, { stdio: "inherit" });
}

try {
  compileAndRun("transition-math", [
    "-std=c11",
    "tests/ios/RNSharedElementTransitionMathTests.c",
  ]);
  compileAndRun("transition-geometry", [
    "-std=c11",
    "tests/ios/RNSharedElementTransitionGeometryTests.c",
    "-framework",
    "CoreGraphics",
  ]);
  compileAndRun("snapshot-geometry", [
    "-std=c11",
    "tests/ios/RNSharedElementSnapshotGeometryTests.c",
    "-framework",
    "CoreGraphics",
  ]);
  compileAndRun("node-key", [
    "-fobjc-arc",
    "-x",
    "objective-c",
    "tests/ios/RNSharedElementNodeKeyTests.m",
    "ios/RNSharedElementNodeKey.m",
    "-framework",
    "Foundation",
  ]);
  console.log("Pure iOS native tests passed");
} finally {
  rmSync(output, { recursive: true, force: true });
}
