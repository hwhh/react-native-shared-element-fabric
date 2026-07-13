package com.ijzerenhein.sharedelement;

/** Immutable rendering contract attached to a per-session pixel capture. */
final class RNSharedElementContentMetadata {
  enum Kind {
    NONE("none"),
    PLAIN("view"),
    RAW_IMAGE("image"),
    SNAPSHOT_IMAGE("snapshotImage"),
    SNAPSHOT_VIEW("snapshotView");

    final String eventValue;

    Kind(String eventValue) {
      this.eventValue = eventValue;
    }
  }

  final Kind kind;
  final boolean includesChrome;
  final boolean usesIntrinsicGeometry;

  private RNSharedElementContentMetadata(
          Kind kind,
          boolean includesChrome,
          boolean usesIntrinsicGeometry) {
    this.kind = kind;
    this.includesChrome = includesChrome;
    this.usesIntrinsicGeometry = usesIntrinsicGeometry;
  }

  static RNSharedElementContentMetadata none() {
    return new RNSharedElementContentMetadata(Kind.NONE, false, false);
  }

  static RNSharedElementContentMetadata plain() {
    return new RNSharedElementContentMetadata(Kind.PLAIN, false, false);
  }

  static RNSharedElementContentMetadata rawImage() {
    return new RNSharedElementContentMetadata(Kind.RAW_IMAGE, false, true);
  }

  static RNSharedElementContentMetadata snapshotImage() {
    return new RNSharedElementContentMetadata(Kind.SNAPSHOT_IMAGE, true, false);
  }

  static RNSharedElementContentMetadata compositeContent() {
    return new RNSharedElementContentMetadata(Kind.SNAPSHOT_VIEW, false, false);
  }

  static RNSharedElementContentMetadata leafSnapshot() {
    return new RNSharedElementContentMetadata(Kind.SNAPSHOT_VIEW, true, false);
  }

  boolean shouldDrawInterpolatedChrome() {
    return !includesChrome;
  }
}
