import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const scratch = mkdtempSync(join(tmpdir(), "rn-shared-element-codegen-"));
const schemaPath = join(scratch, "RNSharedElementSpec.schema.json");
const cli = resolve(
  "node_modules/@react-native/codegen/lib/cli/combine/combine-js-to-schema-cli.js"
);

try {
  execFileSync(process.execPath, [
    cli,
    schemaPath,
    "src/specs/RNSharedElementHostNativeComponent.ts",
    "src/specs/NativeRNSharedElementTransitionModule.ts",
    "src/specs/RNSharedElementTransitionNativeComponent.ts",
  ]);

  const schema = JSON.parse(readFileSync(schemaPath, "utf8"));
  const nativeModule = schema.modules?.NativeRNSharedElementTransitionModule;
  const component = schema.modules?.RNSharedElementTransition;
  const host = schema.modules?.RNSharedElementHost;

  if (nativeModule?.moduleName !== "RNSharedElementTransitionModule") {
    throw new Error("The configuration TurboModule is missing from codegen output");
  }
  if (!component?.components?.RNSharedElementTransition) {
    throw new Error("The RNSharedElementTransition component is missing from codegen output");
  }
  if (!host?.components?.RNSharedElementHost) {
    throw new Error("The RNSharedElementHost component is missing from codegen output");
  }
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
