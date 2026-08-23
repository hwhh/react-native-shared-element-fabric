import * as React from "react";
import { Dimensions, StyleSheet, Text, View } from "react-native";

import type {
  LifecycleEvent,
  MeasureEvent,
} from "../specs/RNSharedElementTransitionNativeComponent";
import type {
  SharedElementEndpoint,
  SharedElementOnMeasureEvent,
  SharedElementTransitionProps,
} from "../SharedElementTransition.types";
import type { SharedElementMeasureData } from "./measure";
import type { SharedElementNodeType } from "../types";
import { parseMeasureEvent } from "./measure";
import { parseLifecycleEvent } from "./lifecycle";
import {
  nativeAlignType,
  nativeAnimationType,
  nativeMoveContentType,
  nativeResizeType,
  prepareNode,
} from "./transitionProps";

type RendererProps = Omit<
  SharedElementTransitionProps,
  "position" | "SharedElementComponent"
> &
  Readonly<{
    SharedElementComponent?: React.ElementType;
    nativeProgressProps: Readonly<Record<string, unknown>>;
  }>;

type MeasurementState = Partial<
  Record<SharedElementNodeType, SharedElementMeasureData>
>;

type SessionMeasurements = Readonly<{
  key: string;
  values: MeasurementState;
}>;

const emptyEndpoint: SharedElementEndpoint = {};
const emptyMeasurements: MeasurementState = {};

const debugColors: Readonly<Record<SharedElementNodeType, string>> = {
  startNode: "#82B2E8",
  endNode: "#5EFF9B",
  startAncestor: "#E88F82",
  endAncestor: "#FFDC8F",
};

const debugStyles = StyleSheet.create({
  text: {
    marginLeft: 3,
    marginTop: 3,
    fontSize: 10,
  },
  box: {
    position: "absolute",
    borderWidth: 1,
    borderStyle: "dashed",
  },
});

let availabilityWarningShown = false;

function endpointIdentityKey(endpoint: SharedElementEndpoint) {
  const key = (node: SharedElementEndpoint["node"]) =>
    node
      ? `${node.nodeHandle}:${node.surfaceId ?? 0}:${node.mountGeneration ?? 0}:${
          node.captureMode ?? "default"
        }:${node.hierarchyCapturePixelBudget ?? 0}`
      : "0:0:0:default:0";
  return `${key(endpoint.node)}@${key(endpoint.ancestor)}`;
}

function warnUnavailable() {
  if (availabilityWarningShown) return;
  availabilityWarningShown = true;
  console.warn(
    "RNSharedElementTransition is unavailable. Install and rebuild @hwhh/react-native-shared-element in the host app.",
  );
}

function DebugLayer({
  event,
  name,
}: Readonly<{
  event?: SharedElementMeasureData;
  name: SharedElementNodeType;
}>) {
  if (!event) return null;
  const { layout, style } = event;
  const isContentDifferent =
    layout.x !== layout.contentX ||
    layout.y !== layout.contentY ||
    layout.width !== layout.contentWidth ||
    layout.height !== layout.contentHeight;
  const isFullScreen =
    layout.visibleX === 0 &&
    layout.visibleY === 0 &&
    layout.visibleWidth === Dimensions.get("window").width &&
    layout.visibleHeight === Dimensions.get("window").height;
  const color = debugColors[name];

  return (
    <View pointerEvents="none" style={StyleSheet.absoluteFill}>
      {isContentDifferent ? (
        <View
          style={[
            debugStyles.box,
            {
              left: layout.contentX,
              top: layout.contentY,
              width: layout.contentWidth,
              height: layout.contentHeight,
              borderColor: color,
              opacity: 0.5,
            },
          ]}
        >
          <Text style={[debugStyles.text, { color }]}>Content</Text>
        </View>
      ) : null}
      <View
        style={[
          debugStyles.box,
          {
            left: layout.x,
            top: layout.y,
            width: layout.width,
            height: layout.height,
            borderColor: color,
            borderRadius: style.borderRadius,
          },
        ]}
      >
        <Text
          style={[
            debugStyles.text,
            { color, marginTop: Math.max(style.borderRadius - 7, 3) },
          ]}
        >
          {name}
        </Text>
      </View>
      <View
        style={{
          position: "absolute",
          overflow: "hidden",
          left: layout.visibleX,
          top: layout.visibleY,
          width: layout.visibleWidth,
          height: layout.visibleHeight,
        }}
      >
        <View
          style={{
            position: "absolute",
            left: layout.x - layout.visibleX,
            top: layout.y - layout.visibleY,
            width: layout.width,
            height: layout.height,
            borderRadius: style.borderRadius,
            backgroundColor: isFullScreen ? "transparent" : `${color}80`,
          }}
        />
      </View>
    </View>
  );
}

export function SharedElementTransitionRenderer({
  SharedElementComponent,
  nativeProgressProps,
  start = emptyEndpoint,
  end = emptyEndpoint,
  transitionId = 0,
  active = true,
  retainCapture = false,
  refreshRetainedEnd = false,
  concealStart = true,
  concealEnd = true,
  animation = "move",
  moveContent = "start",
  resize = "auto",
  align = "auto",
  debug = false,
  style,
  onMeasure,
  onLifecycle,
}: RendererProps) {
  const measurementKey = `${transitionId}:${endpointIdentityKey(
    start,
  )}->${endpointIdentityKey(end)}`;
  const [sessionMeasurements, setSessionMeasurements] =
    React.useState<SessionMeasurements>({ key: measurementKey, values: {} });
  const measurements =
    sessionMeasurements.key === measurementKey
      ? sessionMeasurements.values
      : emptyMeasurements;

  const onMeasureNode = React.useCallback(
    (event: Readonly<{ nativeEvent: MeasureEvent }>) => {
      const nativeEvent = parseMeasureEvent(event.nativeEvent);
      if (!nativeEvent) return;
      if (debug) {
        setSessionMeasurements((current) => ({
          key: measurementKey,
          values: {
            ...(current.key === measurementKey ? current.values : {}),
            [nativeEvent.node]: nativeEvent,
          },
        }));
      }
      onMeasure?.({ nativeEvent } satisfies SharedElementOnMeasureEvent);
    },
    [debug, measurementKey, onMeasure],
  );

  const onNativeLifecycle = React.useCallback(
    (event: Readonly<{ nativeEvent: LifecycleEvent }>) => {
      const nativeEvent = parseLifecycleEvent(event.nativeEvent);
      if (nativeEvent) onLifecycle?.({ nativeEvent });
    },
    [onLifecycle],
  );

  React.useEffect(() => {
    if (!SharedElementComponent) warnUnavailable();
  }, [SharedElementComponent]);

  if (!SharedElementComponent) return null;

  return (
    <View pointerEvents="none" style={[style, StyleSheet.absoluteFill]}>
      <SharedElementComponent
        style={StyleSheet.absoluteFill}
        startNode={{
          node: prepareNode(start.node),
          ancestor: prepareNode(start.ancestor),
        }}
        endNode={{
          node: prepareNode(end.node),
          ancestor: prepareNode(end.ancestor),
        }}
        transitionId={transitionId}
        active={active}
        retainCapture={retainCapture}
        refreshRetainedEnd={refreshRetainedEnd}
        concealStart={concealStart}
        concealEnd={concealEnd}
        animation={nativeAnimationType[animation]}
        moveContent={nativeMoveContentType[moveContent]}
        resize={nativeResizeType[resize]}
        align={nativeAlignType[align]}
        onMeasureNode={debug || onMeasure ? onMeasureNode : undefined}
        onLifecycle={onLifecycle ? onNativeLifecycle : undefined}
        {...nativeProgressProps}
      />
      {debug
        ? (Object.keys(debugColors) as SharedElementNodeType[]).map((name) => (
            <DebugLayer key={name} name={name} event={measurements[name]} />
          ))
        : null}
    </View>
  );
}
