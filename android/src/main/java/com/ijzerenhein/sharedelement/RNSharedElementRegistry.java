package com.ijzerenhein.sharedelement;

import android.view.View;

import androidx.annotation.Nullable;

import java.lang.ref.WeakReference;
import java.util.HashMap;
import java.util.Map;

/** React-host scoped registry of mounted Fabric shared-element hosts. */
final class RNSharedElementRegistry {
  private static final class Key {
    final int surfaceId;
    final int reactTag;

    Key(int surfaceId, int reactTag) {
      this.surfaceId = surfaceId;
      this.reactTag = reactTag;
    }

    @Override
    public boolean equals(Object value) {
      if (this == value) return true;
      if (!(value instanceof Key)) return false;
      Key other = (Key) value;
      return surfaceId == other.surfaceId && reactTag == other.reactTag;
    }

    @Override
    public int hashCode() {
      return 31 * surfaceId + reactTag;
    }
  }

  private static final class Entry {
    final WeakReference<View> view;
    final int generation;

    Entry(View view, int generation) {
      this.view = new WeakReference<>(view);
      this.generation = generation;
    }
  }

  private final Map<Key, Entry> entries = new HashMap<>();
  private int nextGeneration = 0;

  synchronized int register(int surfaceId, int reactTag, View view) {
    nextGeneration = nextGeneration == Integer.MAX_VALUE ? 1 : nextGeneration + 1;
    entries.put(new Key(surfaceId, reactTag), new Entry(view, nextGeneration));
    return nextGeneration;
  }

  synchronized void unregister(
      int surfaceId,
      int reactTag,
      int generation,
      View view) {
    Key key = new Key(surfaceId, reactTag);
    Entry entry = entries.get(key);
    if (entry != null && entry.generation == generation && entry.view.get() == view) {
      entries.remove(key);
    }
  }

  @Nullable
  synchronized View resolve(int surfaceId, int reactTag, int generation) {
    Key key = new Key(surfaceId, reactTag);
    Entry entry = entries.get(key);
    View view = entry != null ? entry.view.get() : null;
    if (view == null || entry.generation != generation || !view.isAttachedToWindow()) {
      if (view == null && entry != null) entries.remove(key);
      return null;
    }
    return view;
  }
}
