/**
 * Pure endpoint capture policy shared by the historical JS renderer and its
 * executable contract tests. Native renderers implement the same truth table:
 * MOVE owns one immutable pixel plane, while fade modes own every configured
 * endpoint plane.
 */
export function endpointRequiresContent(
  animationIsMove: boolean,
  movePrefersEnd: boolean,
  startConfigured: boolean,
  endConfigured: boolean,
  endpointIsEnd: boolean,
): boolean {
  if (!animationIsMove) {
    return endpointIsEnd ? endConfigured : startConfigured;
  }

  const moveUsesEnd =
    (movePrefersEnd && endConfigured) || (!startConfigured && endConfigured);
  return endpointIsEnd
    ? moveUsesEnd
    : startConfigured && !moveUsesEnd;
}
