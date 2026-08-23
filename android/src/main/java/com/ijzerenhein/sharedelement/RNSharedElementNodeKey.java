package com.ijzerenhein.sharedelement;

/** Immutable endpoint/ancestor identity for one mounted Fabric generation. */
final class RNSharedElementNodeKey {
  final int surfaceId;
  final int reactTag;
  final int mountGeneration;
  final boolean isParent;
  final RNSharedElementCaptureMode captureMode;
  final int hierarchyCapturePixelBudget;
  final int ancestorSurfaceId;
  final int ancestorTag;
  final int ancestorGeneration;

  RNSharedElementNodeKey(
      int surfaceId,
      int reactTag,
      int mountGeneration,
      boolean isParent,
      int captureMode,
      int hierarchyCapturePixelBudget,
      int ancestorSurfaceId,
      int ancestorTag,
      int ancestorGeneration) {
    this.surfaceId = surfaceId;
    this.reactTag = reactTag;
    this.mountGeneration = mountGeneration;
    this.isParent = isParent;
    this.captureMode = RNSharedElementCaptureMode.fromValue(captureMode);
    this.hierarchyCapturePixelBudget = Math.max(0, hierarchyCapturePixelBudget);
    this.ancestorSurfaceId = ancestorSurfaceId;
    this.ancestorTag = ancestorTag;
    this.ancestorGeneration = ancestorGeneration;
  }

  @Override
  public boolean equals(Object value) {
    if (this == value) return true;
    if (!(value instanceof RNSharedElementNodeKey)) return false;
    RNSharedElementNodeKey other = (RNSharedElementNodeKey) value;
    return surfaceId == other.surfaceId
        && reactTag == other.reactTag
        && mountGeneration == other.mountGeneration
        && isParent == other.isParent
        && captureMode == other.captureMode
        && hierarchyCapturePixelBudget == other.hierarchyCapturePixelBudget
        && ancestorSurfaceId == other.ancestorSurfaceId
        && ancestorTag == other.ancestorTag
        && ancestorGeneration == other.ancestorGeneration;
  }

  @Override
  public int hashCode() {
    int result = surfaceId;
    result = 31 * result + reactTag;
    result = 31 * result + mountGeneration;
    result = 31 * result + (isParent ? 1 : 0);
    result = 31 * result + captureMode.ordinal();
    result = 31 * result + hierarchyCapturePixelBudget;
    result = 31 * result + ancestorSurfaceId;
    result = 31 * result + ancestorTag;
    result = 31 * result + ancestorGeneration;
    return result;
  }
}
