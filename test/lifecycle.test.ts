import { parseLifecycleEvent } from "../src/internal/lifecycle";

const identity = {
  nodeHandle: 42,
  surfaceId: 7,
  mountGeneration: 3,
};

it("parses a generation-addressed lifecycle event", () => {
  expect(
    parseLifecycleEvent({
      transitionId: 9,
      phase: "ready",
      reason: "",
      startNode: identity,
      endNode: { ...identity, nodeHandle: 84 },
    })
  ).toEqual({
    transitionId: 9,
    phase: "ready",
    reason: "",
    startNode: identity,
    endNode: { ...identity, nodeHandle: 84 },
  });
});

it("rejects unknown phases and non-finite identity data", () => {
  expect(
    parseLifecycleEvent({
      transitionId: 9,
      phase: "almost-ready",
      reason: "",
      startNode: identity,
      endNode: identity,
    })
  ).toBeNull();
  expect(
    parseLifecycleEvent({
      transitionId: 9,
      phase: "invalidated",
      reason: "semantic invalidation belongs to the coordinator",
      startNode: identity,
      endNode: identity,
    })
  ).toBeNull();
  expect(
    parseLifecycleEvent({
      transitionId: 9,
      phase: "ready",
      reason: "",
      startNode: { ...identity, mountGeneration: Number.NaN },
      endNode: identity,
    })
  ).toBeNull();
  expect(
    parseLifecycleEvent({
      transitionId: 9,
      phase: "ready",
      reason: "",
      startNode: { nodeHandle: 42, surfaceId: 0, mountGeneration: 3 },
      endNode: identity,
    })
  ).toBeNull();
});

it("accepts an all-zero identity for an intentionally absent endpoint", () => {
  expect(
    parseLifecycleEvent({
      transitionId: 9,
      phase: "start-ready",
      reason: "",
      startNode: identity,
      endNode: { nodeHandle: 0, surfaceId: 0, mountGeneration: 0 },
    })
  ).toMatchObject({
    transitionId: 9,
    endNode: { nodeHandle: 0, surfaceId: 0, mountGeneration: 0 },
  });
});
