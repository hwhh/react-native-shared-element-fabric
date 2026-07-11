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
 * `config` is typed as Object (UnsafeObject) so the freeform
 * `{ imageResolvers: string[][] }` payload passes through untyped — it is only
 * consumed natively on iOS.
 *
 * Uses the nullable `get` (NOT getEnforcing) so web / unlinked builds yield null
 * and the existing "not available" warning path still fires.
 */
export interface Spec extends TurboModule {
  configure(config: Object): Promise<boolean>;
}

export default TurboModuleRegistry.get<Spec>("RNSharedElementTransitionModule");
