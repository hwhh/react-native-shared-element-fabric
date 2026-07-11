import { findNodeHandle } from "react-native";

import type {
  SharedElementNode,
  SharedElementParentInstance,
} from "./types";

export type NativeNodeRef = Parameters<typeof findNodeHandle>[0];

export function nodeFromRef(
  ref: NativeNodeRef,
  isParent = false,
  parentInstance?: SharedElementParentInstance
): SharedElementNode | null {
  const nodeHandle = ref ? findNodeHandle(ref) : undefined;
  return nodeHandle
    ? {
        ref,
        nodeHandle,
        surfaceId: 0,
        mountGeneration: 0,
        isParent,
        parentInstance,
      }
    : null;
}
