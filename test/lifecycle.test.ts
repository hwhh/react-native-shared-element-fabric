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
      phase: "ready",
      reason: "",
      startNode: { ...identity, mountGeneration: Number.NaN },
      endNode: identity,
    })
  ).toBeNull();
});
