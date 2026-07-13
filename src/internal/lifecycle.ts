import type { LifecycleEvent } from "../specs/RNSharedElementTransitionNativeComponent";
import type {
  SharedElementIdentity,
  SharedElementTransitionLifecycleData,
  SharedElementTransitionPhase,
} from "../types";

const phases: ReadonlySet<string> = new Set<SharedElementTransitionPhase>([
  "start-ready",
  "end-ready",
  "ready",
  "restored",
  "capture-failed",
]);

function finiteInteger(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value)
    ? Math.trunc(value)
    : null;
}

function parseIdentity(
  value: LifecycleEvent["startNode"]
): SharedElementIdentity | null {
  const nodeHandle = finiteInteger(value?.nodeHandle);
  const surfaceId = finiteInteger(value?.surfaceId);
  const mountGeneration = finiteInteger(value?.mountGeneration);
  if (nodeHandle == null || surfaceId == null || mountGeneration == null) {
    return null;
  }
  const isEmpty = nodeHandle === 0 && surfaceId === 0 && mountGeneration === 0;
  const isMounted = nodeHandle > 0 && surfaceId > 0 && mountGeneration > 0;
  if (!isEmpty && !isMounted) return null;
  return { nodeHandle, surfaceId, mountGeneration };
}

export function parseLifecycleEvent(
  event: LifecycleEvent
): SharedElementTransitionLifecycleData | null {
  const transitionId = finiteInteger(event.transitionId);
  const startNode = parseIdentity(event.startNode);
  const endNode = parseIdentity(event.endNode);
  if (
    transitionId == null ||
    !phases.has(event.phase) ||
    typeof event.reason !== "string" ||
    !startNode ||
    !endNode
  ) {
    return null;
  }

  return {
    transitionId,
    phase: event.phase as SharedElementTransitionPhase,
    reason: event.reason,
    startNode,
    endNode,
  };
}
