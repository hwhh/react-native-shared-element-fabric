import { Rect } from "./Rect.web";
import type { IHTMLElement } from "./types";

export class RNSharedElementContent {
  public readonly element: IHTMLElement;
  public readonly size: Rect;
  public readonly cloneDescendants: boolean;

  constructor(
    element: IHTMLElement,
    size: Rect,
    cloneDescendants: boolean = true
  ) {
    this.element = element;
    this.size = size;
    this.cloneDescendants = cloneDescendants;
  }

  cloneElement(): IHTMLElement {
    const clone = this.element.cloneNode(
      this.cloneDescendants
    ) as IHTMLElement;
    if (!this.cloneDescendants) {
      // A shallow clone retains surface classes/inline chrome while excluding
      // descendant content. Clear root image sources as well so IMG and
      // CSS-background endpoints remain style-only.
      clone.removeAttribute("src");
      clone.removeAttribute("srcset");
      clone.style.backgroundImage = "none";
    }
    return clone;
  }

  static getSize(element: IHTMLElement): Promise<Rect | null> {
    return new Promise((resolve) => {
      if (element.style.backgroundImage) {
        const img = document.createElement("img");
        img.onload = () => {
          resolve(
            new Rect({
              x: 0,
              y: 0,
              width: img.width,
              height: img.height,
            })
          );
        };
        img.onerror = () => resolve(null);
        const url = element.style.backgroundImage;
        img.src = url.substring(5, url.length - 2);
        return;
      }
      resolve(
        new Rect({
          x: 0,
          y: 0,
          width: element.clientWidth || 0,
          height: element.clientHeight || 0,
        })
      );
    });
  }

  static getLayout(
    layout: Rect,
    content: RNSharedElementContent | null,
    resizeMode: string,
    reverse?: boolean
  ) {
    if (!content) return layout;
    if (!content.element.style.backgroundImage) return layout;
    let { width, height } = layout;
    const contentAspectRatio = content.size.width / content.size.height;
    const lo = width / height < contentAspectRatio;
    const aspectRatioCriteria = reverse ? !lo : lo;
    switch (resizeMode) {
      case "stretch":
      case "100% 100%":
        // nop
        break;
      case "cover":
        if (aspectRatioCriteria) {
          width = height * contentAspectRatio;
        } else {
          height = width / contentAspectRatio;
        }
        break;
      case "center":
        width = content.size.width;
        height = content.size.height;
        break;
      case "contain":
      default:
        if (aspectRatioCriteria) {
          height = width / contentAspectRatio;
        } else {
          width = height * contentAspectRatio;
        }
        break;
    }
    return new Rect({
      x: layout.x + (layout.width - width) / 2,
      y: layout.y + (layout.height - height) / 2,
      width,
      height,
    });
  }
}
