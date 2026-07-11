import { parseMeasureEvent } from "../src/internal/measure";
import type { MeasureEvent } from "../src/specs/RNSharedElementTransitionNativeComponent";

const event: MeasureEvent = {
  node: "startNode",
  layout: {
    x: 1,
    y: 2,
    width: 3,
    height: 4,
    visibleX: 1,
    visibleY: 2,
    visibleWidth: 3,
    visibleHeight: 4,
    contentX: 1,
    contentY: 2,
    contentWidth: 3,
    contentHeight: 4,
  },
  contentType: "image",
  style: { borderRadius: 8 },
};

describe("measure event boundary", () => {
  it("accepts a complete native payload", () => {
    expect(parseMeasureEvent(event)).toEqual(event);
  });

  it("normalizes Android draw-adapter names", () => {
    expect(parseMeasureEvent({ ...event, contentType: "generic" })?.contentType).toBe(
      "snapshotImage"
    );
    expect(parseMeasureEvent({ ...event, contentType: "view" })?.contentType).toBe(
      "snapshotView"
    );
  });

  it("rejects unknown or non-finite payloads", () => {
    expect(parseMeasureEvent({ ...event, node: "oldGeneration" })).toBeNull();
    expect(
      parseMeasureEvent({
        ...event,
        layout: { ...event.layout, width: Number.NaN },
      })
    ).toBeNull();
  });
});
