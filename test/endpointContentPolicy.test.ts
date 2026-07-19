import { endpointRequiresContent } from "../src/internal/endpointContentPolicy";

describe("endpoint content capture policy", () => {
  const required = (
    animationIsMove: boolean,
    movePrefersEnd: boolean,
    startConfigured: boolean,
    endConfigured: boolean,
  ) => ({
    start: endpointRequiresContent(
      animationIsMove,
      movePrefersEnd,
      startConfigured,
      endConfigured,
      false,
    ),
    end: endpointRequiresContent(
      animationIsMove,
      movePrefersEnd,
      startConfigured,
      endConfigured,
      true,
    ),
  });

  it("captures only the selected MOVE endpoint when both exist", () => {
    expect(required(true, false, true, true)).toEqual({
      start: true,
      end: false,
    });
    expect(required(true, true, true, true)).toEqual({
      start: false,
      end: true,
    });
  });

  it("falls back to the sole MOVE endpoint regardless of preference", () => {
    expect(required(true, true, true, false)).toEqual({
      start: true,
      end: false,
    });
    expect(required(true, false, false, true)).toEqual({
      start: false,
      end: true,
    });
    expect(required(true, false, false, false)).toEqual({
      start: false,
      end: false,
    });
  });

  it("requires every configured endpoint for all non-MOVE animations", () => {
    expect(required(false, false, true, true)).toEqual({
      start: true,
      end: true,
    });
    expect(required(false, true, true, false)).toEqual({
      start: true,
      end: false,
    });
    expect(required(false, false, false, true)).toEqual({
      start: false,
      end: true,
    });
  });
});
