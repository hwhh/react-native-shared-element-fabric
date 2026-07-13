package com.ijzerenhein.sharedelement;

import android.view.ViewGroup;

import androidx.annotation.Nullable;

import com.facebook.react.views.view.ReactViewGroup;

/** One clipping policy for capture and ancestor-visible geometry. */
final class RNSharedElementClipping {
  private RNSharedElementClipping() {}

  static boolean clipsTransitionBounds(ViewGroup viewGroup) {
    return viewGroup.getClipChildren()
        || viewGroup.getClipBounds() != null
        || (viewGroup instanceof ReactViewGroup
            && hasNonVisibleOverflow(((ReactViewGroup) viewGroup).getOverflow()));
  }

  static boolean hasNonVisibleOverflow(@Nullable String overflow) {
    return overflow != null && !"visible".equals(overflow);
  }
}
