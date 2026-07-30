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
    "src/specs/RNSharedElementProgressHubNativeComponent.ts",
  ]);

  const schema = JSON.parse(readFileSync(schemaPath, "utf8"));
  const nativeModule = schema.modules?.NativeRNSharedElementTransitionModule;
  const component = schema.modules?.RNSharedElementTransition;
  const host = schema.modules?.RNSharedElementHost;
  const progressHub = schema.modules?.RNSharedElementProgressHub;

  if (nativeModule?.moduleName !== "RNSharedElementTransitionModule") {
    throw new Error("The configuration TurboModule is missing from codegen output");
  }
  if (!component?.components?.RNSharedElementTransition) {
    throw new Error("The RNSharedElementTransition component is missing from codegen output");
  }
  if (!host?.components?.RNSharedElementHost) {
    throw new Error("The RNSharedElementHost component is missing from codegen output");
  }
  if (!progressHub?.components?.RNSharedElementProgressHub) {
    throw new Error("The RNSharedElementProgressHub component is missing from codegen output");
  }
  const transitionProps =
    component.components.RNSharedElementTransition.props ?? [];
  if (!transitionProps.some((prop) => prop.name === "hubId")) {
    throw new Error("The RNSharedElementTransition hubId prop is missing from codegen output");
  }
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
