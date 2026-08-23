export interface IRect {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}

export type CSSStyleDeclaration = Readonly<{
  opacity: string | number;
  backgroundColor: string | number[];
  backgroundImage: string;
  backgroundSize: string;
}>;

export type IHTMLElement = HTMLElement;

export type RNSharedElementNodeConfig = {
  nodeHandle: IHTMLElement;
  isParent: boolean;
  captureMode: number;
  hierarchyCapturePixelBudget: number;
  nodeStyle: Readonly<Record<string, unknown>>;
};

export enum RNSharedElementCaptureMode {
  Default = 0,
  Hierarchy = 1,
  Chrome = 2,
}

export enum RNSharedElementAnimation {
  Move = 0,
  Fade = 1,
  FadeIn = 2,
  FadeOut = 3,
}

export enum RNSharedElementMoveContent {
  Start = 0,
  End = 1,
}

export enum RNSharedElementResize {
  Auto = 0,
  Stretch = 1,
  Clip = 2,
  None = 3,
}

export enum RNSharedElementAlign {
  Auto = 0,
  LeftTop = 1,
  LeftCenter = 2,
  LeftBottom = 3,
  RightTop = 4,
  RightCenter = 5,
  RightBottom = 6,
  CenterTop = 7,
  CenterCenter = 8,
  CenterBottom = 9,
}
