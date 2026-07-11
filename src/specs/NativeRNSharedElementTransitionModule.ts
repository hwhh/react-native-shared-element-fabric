import type { TurboModule } from "react-native";
import { TurboModuleRegistry } from "react-native";

/**
 * Codegen TurboModule spec for the standalone configure() module.
 *
 * FROZEN module name: "RNSharedElementTransitionModule" — DISTINCT from the
 * Fabric component ("RNSharedElementTransition") to sidestep any component /
 * module registry collision. Under Fabric, view managers are NOT NativeModules,
 * so the old `NativeModules.RNSharedElementTransition.configure(...)` path is
 * dead; configure now lives here.
 *
 * The configuration wire is deliberately narrow and codegen-safe. Android
 * currently treats it as a no-op; iOS uses the resolver paths for supported
 * third-party image views.
 *
 * Uses the nullable `get` (NOT getEnforcing) so web / unlinked builds yield null
 * and the existing "not available" warning path still fires.
 */
export type RNSharedElementConfigureOptions = Readonly<{
  imageResolvers: readonly (readonly string[])[];
}>;

export interface Spec extends TurboModule {
  configure(config: RNSharedElementConfigureOptions): Promise<boolean>;
}

export default TurboModuleRegistry.get<Spec>("RNSharedElementTransitionModule");
