package com.ijzerenhein.sharedelement;

/** Pure, platform-independent shared-element frame geometry. */
final class RNSharedElementGeometry {
  enum ContentMode {
    STRETCH,
    CONTAIN,
    COVER,
    CENTER_INSIDE
  }

  static final class ContentSpec {
    float width;
    float height;
    ContentMode startMode = ContentMode.STRETCH;
    ContentMode endMode = ContentMode.STRETCH;

    ContentSpec set(
            float width,
            float height,
            ContentMode startMode,
            ContentMode endMode) {
      this.width = positiveFiniteOrZero(width);
      this.height = positiveFiniteOrZero(height);
      this.startMode = startMode != null ? startMode : ContentMode.STRETCH;
      this.endMode = endMode != null ? endMode : ContentMode.STRETCH;
      return this;
    }
  }

  private RNSharedElementGeometry() {
  }

  /**
   * Evaluates a complete frame into caller-owned output.
   *
   * <p>{@code auto} follows each content's endpoint image modes. Generic views are represented by
   * {@code STRETCH}/{@code STRETCH} specs, making the same evaluator work for every content type.
   * {@code clip} and {@code none} retain the natural endpoint sizes; their sole geometry difference
   * is whether the container clips overflowing content.</p>
   */
  static void evaluateInto(
          RNSharedElementFrameState out,
          RNSharedElementFrameState.Rect startContainer,
          RNSharedElementFrameState.Rect endContainer,
          ContentSpec startContent,
          ContentSpec endContent,
          float progress,
          RNSharedElementResize resize,
          RNSharedElementAlign align) {
    float position = unitProgress(progress);
    RNSharedElementResize resolvedResize = resize != null ? resize : RNSharedElementResize.AUTO;
    RNSharedElementAlign resolvedAlign = align != null ? align : RNSharedElementAlign.AUTO;

    interpolateInto(out.container, startContainer, endContainer, position);
    evaluateContentInto(
            out,
            out.startContent,
            startContainer,
            endContainer,
            startContent,
            position,
            resolvedResize,
            resolvedAlign,
            true);
    evaluateContentInto(
            out,
            out.endContent,
            startContainer,
            endContainer,
            endContent,
            position,
            resolvedResize,
            resolvedAlign,
            false);
    out.clipsContent = resolvedResize != RNSharedElementResize.NONE;
  }

  /** Computes an endpoint's natural content layout, centered within its container. */
  static void layoutContentInto(
          RNSharedElementFrameState.Rect out,
          RNSharedElementFrameState.Rect container,
          ContentSpec content,
          ContentMode mode) {
    float containerWidth = container.width();
    float containerHeight = container.height();
    float width = containerWidth;
    float height = containerHeight;

    if (content != null && content.width > 0.0f && content.height > 0.0f) {
      ContentMode resolvedMode = mode != null ? mode : ContentMode.STRETCH;
      float scale;
      switch (resolvedMode) {
        case CONTAIN:
          scale = uniformScale(containerWidth, containerHeight, content.width, content.height, false);
          width = content.width * scale;
          height = content.height * scale;
          break;
        case COVER:
          scale = uniformScale(containerWidth, containerHeight, content.width, content.height, true);
          width = content.width * scale;
          height = content.height * scale;
          break;
        case CENTER_INSIDE:
          scale = Math.min(
                  1.0f,
                  uniformScale(containerWidth, containerHeight, content.width, content.height, false));
          width = content.width * scale;
          height = content.height * scale;
          break;
        case STRETCH:
          break;
      }
    }

    alignSizeInto(out, container, width, height, RNSharedElementAlign.CENTER_CENTER);
  }

  private static void evaluateContentInto(
          RNSharedElementFrameState state,
          RNSharedElementFrameState.Rect out,
          RNSharedElementFrameState.Rect startContainer,
          RNSharedElementFrameState.Rect endContainer,
          ContentSpec content,
          float progress,
          RNSharedElementResize resize,
          RNSharedElementAlign align,
          boolean startLayer) {
    layoutContentInto(
            state.scratchStart,
            startContainer,
            content,
            content != null ? content.startMode : ContentMode.STRETCH);
    layoutContentInto(
            state.scratchEnd,
            endContainer,
            content,
            content != null ? content.endMode : ContentMode.STRETCH);

    float width;
    float height;
    switch (resize) {
      case STRETCH:
        width = state.container.width();
        height = state.container.height();
        break;
      case CLIP:
      case NONE:
        RNSharedElementFrameState.Rect naturalEndpoint =
                startLayer ? state.scratchStart : state.scratchEnd;
        width = naturalEndpoint.width();
        height = naturalEndpoint.height();
        break;
      case AUTO:
      default:
        width = lerp(state.scratchStart.width(), state.scratchEnd.width(), progress);
        height = lerp(state.scratchStart.height(), state.scratchEnd.height(), progress);
        break;
    }

    alignSizeInto(out, state.container, width, height, align);
  }

  private static void alignSizeInto(
          RNSharedElementFrameState.Rect out,
          RNSharedElementFrameState.Rect container,
          float requestedWidth,
          float requestedHeight,
          RNSharedElementAlign align) {
    float width = positiveFiniteOrZero(requestedWidth);
    float height = positiveFiniteOrZero(requestedHeight);
    float horizontalSpace = container.width() - width;
    float verticalSpace = container.height() - height;
    float left;
    float top;

    switch (align != null ? align : RNSharedElementAlign.AUTO) {
      case LEFT_TOP:
        left = container.left;
        top = container.top;
        break;
      case LEFT_CENTER:
        left = container.left;
        top = container.top + (verticalSpace * 0.5f);
        break;
      case LEFT_BOTTOM:
        left = container.left;
        top = container.top + verticalSpace;
        break;
      case RIGHT_TOP:
        left = container.left + horizontalSpace;
        top = container.top;
        break;
      case RIGHT_CENTER:
        left = container.left + horizontalSpace;
        top = container.top + (verticalSpace * 0.5f);
        break;
      case RIGHT_BOTTOM:
        left = container.left + horizontalSpace;
        top = container.top + verticalSpace;
        break;
      case CENTER_TOP:
        left = container.left + (horizontalSpace * 0.5f);
        top = container.top;
        break;
      case CENTER_BOTTOM:
        left = container.left + (horizontalSpace * 0.5f);
        top = container.top + verticalSpace;
        break;
      case AUTO:
      case CENTER_CENTER:
      default:
        left = container.left + (horizontalSpace * 0.5f);
        top = container.top + (verticalSpace * 0.5f);
        break;
    }
    out.set(left, top, left + width, top + height);
  }

  private static void interpolateInto(
          RNSharedElementFrameState.Rect out,
          RNSharedElementFrameState.Rect start,
          RNSharedElementFrameState.Rect end,
          float progress) {
    out.set(
            lerp(start.left, end.left, progress),
            lerp(start.top, end.top, progress),
            lerp(start.right, end.right, progress),
            lerp(start.bottom, end.bottom, progress));
  }

  private static float uniformScale(
          float containerWidth,
          float containerHeight,
          float contentWidth,
          float contentHeight,
          boolean cover) {
    if (containerWidth <= 0.0f || containerHeight <= 0.0f
            || contentWidth <= 0.0f || contentHeight <= 0.0f) {
      return 0.0f;
    }
    float horizontalScale = containerWidth / contentWidth;
    float verticalScale = containerHeight / contentHeight;
    return cover
            ? Math.max(horizontalScale, verticalScale)
            : Math.min(horizontalScale, verticalScale);
  }

  private static float unitProgress(float progress) {
    if (!Float.isFinite(progress)) return 0.0f;
    return Math.max(0.0f, Math.min(1.0f, progress));
  }

  private static float lerp(float start, float end, float progress) {
    return start + ((end - start) * progress);
  }

  private static float positiveFiniteOrZero(float value) {
    return Float.isFinite(value) && value > 0.0f ? value : 0.0f;
  }
}
