package com.ijzerenhein.sharedelement;

import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Color;
import android.graphics.Matrix;
import android.view.View;
import android.view.ViewParent;
import android.widget.ImageView;
import android.content.Context;
import androidx.annotation.Size;

import com.facebook.react.bridge.ColorPropConverter;
import com.facebook.react.bridge.ReadableMap;
import com.facebook.react.bridge.ReadableType;
import com.facebook.react.uimanager.BackgroundStyleApplicator;
import com.facebook.react.uimanager.LengthPercentage;
import com.facebook.react.uimanager.PixelUtil;
import com.facebook.react.uimanager.style.BorderRadiusProp;
import com.facebook.react.uimanager.style.BorderStyle;
import com.facebook.react.uimanager.style.LogicalEdge;
import com.facebook.drawee.view.GenericDraweeView;
import com.facebook.drawee.drawable.ScalingUtils.ScaleType;
import com.facebook.react.views.image.ImageResizeMode;
import com.facebook.react.modules.i18nmanager.I18nUtil;

public class RNSharedElementStyle {
  // static private final String LOG_TAG = "RNSharedElementStyle";

  static Rect EMPTY_RECT = new Rect();
  static RectF EMPTY_RECTF = new RectF();

  static int PROP_OPACITY = 1 << 0;
  static int PROP_ELEVATION = 1 << 1;
  static int PROP_BACKGROUND_COLOR = 1 << 2;
  static int PROP_BORDER_COLOR = 1 << 3;
  static int PROP_BORDER_WIDTH = 1 << 4;
  static int PROP_BORDER_STYLE = 1 << 5;
  static int PROP_BORDER_TOPLEFTRADIUS = 1 << 6;
  static int PROP_BORDER_TOPRIGHTRADIUS = 1 << 7;
  static int PROP_BORDER_BOTTOMLEFTRADIUS = 1 << 8;
  static int PROP_BORDER_BOTTOMRIGHT_RADIUS = 1 << 9;
  static int PROP_BORDER =
          PROP_BORDER_COLOR +
                  PROP_BORDER_WIDTH +
                  PROP_BORDER_STYLE +
                  PROP_BORDER_TOPLEFTRADIUS +
                  PROP_BORDER_TOPRIGHTRADIUS +
                  PROP_BORDER_BOTTOMLEFTRADIUS +
                  PROP_BORDER_BOTTOMRIGHT_RADIUS;
  static int PROP_SCALETYPE = 1 << 10;

  RectF layout = new RectF(); // absolute layout on screen
  Rect frame = new Rect(); // frame rect relative to parent
  RectF ancestorLayout = new RectF(); // absolute layout on screen
  Matrix ancestorTransform = new Matrix();
  ScaleType scaleType = ScaleType.FIT_XY;
  int backgroundColor = Color.TRANSPARENT;
  float opacity = 1;
  float borderTopLeftRadius = 0;
  float borderTopRightRadius = 0;
  float borderBottomLeftRadius = 0;
  float borderBottomRightRadius = 0;
  float borderWidth = 0;
  int borderColor = Color.TRANSPARENT;
  String borderStyle = "solid";
  float elevation = 0;

  RNSharedElementStyle() {
    // nop
  }

  RNSharedElementStyle(ReadableMap config, Context context) {
    if (config == null) return;

    // Pre-fill the style with the style-config
    Double configuredOpacity = configuredFiniteNumber(config, "opacity");
    if (configuredOpacity != null) opacity = configuredOpacity.floatValue();
    backgroundColor = configuredColor(config, "backgroundColor", context, backgroundColor);
    borderColor = configuredColor(config, "borderColor", context, borderColor);
    Float configuredBorderWidth = configuredDip(config, "borderWidth");
    if (configuredBorderWidth != null) borderWidth = configuredBorderWidth;
    String configuredBorderStyle = configuredEnum(
            config, "borderStyle", "solid", "dotted", "dashed");
    if (configuredBorderStyle != null) borderStyle = configuredBorderStyle;
    String configuredResizeMode = configuredEnum(
            config, "resizeMode", "cover", "contain", "stretch", "repeat", "center");
    if (configuredResizeMode != null)
      scaleType = ImageResizeMode.toScaleType(configuredResizeMode);
    Float configuredElevation = configuredDip(config, "elevation");
    if (configuredElevation != null) elevation = configuredElevation;

    // Border-radius
    boolean isRTL = I18nUtil.getInstance().isRTL(context);
    Float borderRadius = configuredDip(config, "borderRadius");
    if (borderRadius != null) {
      borderTopLeftRadius = borderRadius;
      borderTopRightRadius = borderRadius;
      borderBottomLeftRadius = borderRadius;
      borderBottomRightRadius = borderRadius;
    }
    borderRadius = configuredDip(config, "borderTopEndRadius");
    if (borderRadius != null) {
      if (isRTL) {
        borderTopLeftRadius = borderRadius;
      } else {
        borderTopRightRadius = borderRadius;
      }
    }
    borderRadius = configuredDip(config, "borderTopStartRadius");
    if (borderRadius != null) {
      if (isRTL) {
        borderTopRightRadius = borderRadius;
      } else {
        borderTopLeftRadius = borderRadius;
      }
    }
    borderRadius = configuredDip(config, "borderBottomEndRadius");
    if (borderRadius != null) {
      if (isRTL) {
        borderBottomLeftRadius = borderRadius;
      } else {
        borderBottomRightRadius = borderRadius;
      }
    }
    borderRadius = configuredDip(config, "borderBottomStartRadius");
    if (borderRadius != null) {
      if (isRTL) {
        borderBottomRightRadius = borderRadius;
      } else {
        borderBottomLeftRadius = borderRadius;
      }
    }
    borderRadius = configuredDip(config, "borderTopLeftRadius");
    if (borderRadius != null) borderTopLeftRadius = borderRadius;
    borderRadius = configuredDip(config, "borderTopRightRadius");
    if (borderRadius != null) borderTopRightRadius = borderRadius;
    borderRadius = configuredDip(config, "borderBottomLeftRadius");
    if (borderRadius != null) borderBottomLeftRadius = borderRadius;
    borderRadius = configuredDip(config, "borderBottomRightRadius");
    if (borderRadius != null) borderBottomRightRadius = borderRadius;
  }

  private static Double configuredFiniteNumber(ReadableMap config, String key) {
    if (!config.hasKey(key) || config.isNull(key)) return null;
    try {
      if (config.getType(key) != ReadableType.Number) return null;
      double value = config.getDouble(key);
      return Double.isNaN(value) || Double.isInfinite(value) ? null : value;
    } catch (RuntimeException ignored) {
      return null;
    }
  }

  private static Float configuredDip(ReadableMap config, String key) {
    Double value = configuredFiniteNumber(config, key);
    return value == null ? null : PixelUtil.toPixelFromDIP(value.floatValue());
  }

  private static String configuredEnum(ReadableMap config, String key, String... allowed) {
    if (!config.hasKey(key) || config.isNull(key)) return null;
    try {
      if (config.getType(key) != ReadableType.String) return null;
      String value = config.getString(key);
      for (String candidate : allowed) {
        if (candidate.equals(value)) return value;
      }
      return null;
    } catch (RuntimeException ignored) {
      return null;
    }
  }

  private static int configuredColor(
          ReadableMap config,
          String key,
          Context context,
          int fallback) {
    if (!config.hasKey(key) || config.isNull(key)) return fallback;

    try {
      ReadableType type = config.getType(key);
      Object value;
      if (type == ReadableType.Number) {
        value = config.getDouble(key);
      } else if (type == ReadableType.Map) {
        value = config.getMap(key);
      } else {
        return fallback;
      }
      return ColorPropConverter.getColor(value, context, fallback);
    } catch (RuntimeException ignored) {
      return fallback;
    }
  }

  /** Overlays actual mounted-view chrome on the JS style bag, which may be empty under Fabric. */
  static void applyNativeStyle(View view, RNSharedElementStyle style) {
    Integer backgroundColor = BackgroundStyleApplicator.getBackgroundColor(view);
    if (backgroundColor != null) style.backgroundColor = backgroundColor;

    Float borderWidth = firstBorderWidth(view);
    if (borderWidth != null) style.borderWidth = PixelUtil.toPixelFromDIP(borderWidth);
    Integer borderColor = firstBorderColor(view);
    if (borderColor != null) style.borderColor = borderColor;
    BorderStyle borderStyle = BackgroundStyleApplicator.getBorderStyle(view);
    if (borderStyle != null) {
      switch (borderStyle) {
        case DASHED:
          style.borderStyle = "dashed";
          break;
        case DOTTED:
          style.borderStyle = "dotted";
          break;
        case SOLID:
        default:
          style.borderStyle = "solid";
          break;
      }
    }

    float referenceSizeDip = PixelUtil.toDIPFromPixel(
            Math.min(view.getWidth(), view.getHeight()));
    style.borderTopLeftRadius = nativeRadius(
            view,
            BorderRadiusProp.BORDER_TOP_LEFT_RADIUS,
            referenceSizeDip,
            style.borderTopLeftRadius);
    style.borderTopRightRadius = nativeRadius(
            view,
            BorderRadiusProp.BORDER_TOP_RIGHT_RADIUS,
            referenceSizeDip,
            style.borderTopRightRadius);
    style.borderBottomRightRadius = nativeRadius(
            view,
            BorderRadiusProp.BORDER_BOTTOM_RIGHT_RADIUS,
            referenceSizeDip,
            style.borderBottomRightRadius);
    style.borderBottomLeftRadius = nativeRadius(
            view,
            BorderRadiusProp.BORDER_BOTTOM_LEFT_RADIUS,
            referenceSizeDip,
            style.borderBottomLeftRadius);

    if (view instanceof GenericDraweeView) {
      ScaleType nativeScaleType = ((GenericDraweeView) view)
              .getHierarchy()
              .getActualImageScaleType();
      if (nativeScaleType != null) style.scaleType = nativeScaleType;
    } else if (view instanceof ImageView) {
      style.scaleType = scaleTypeForImageView((ImageView) view);
    }
    style.elevation = view.getElevation();
  }

  private static Float firstBorderWidth(View view) {
    Float value = BackgroundStyleApplicator.getBorderWidth(view, LogicalEdge.ALL);
    if (value != null) return value;
    value = BackgroundStyleApplicator.getBorderWidth(view, LogicalEdge.LEFT);
    if (value != null) return value;
    value = BackgroundStyleApplicator.getBorderWidth(view, LogicalEdge.TOP);
    if (value != null) return value;
    value = BackgroundStyleApplicator.getBorderWidth(view, LogicalEdge.RIGHT);
    return value != null
            ? value
            : BackgroundStyleApplicator.getBorderWidth(view, LogicalEdge.BOTTOM);
  }

  private static Integer firstBorderColor(View view) {
    Integer value = BackgroundStyleApplicator.getBorderColor(view, LogicalEdge.ALL);
    if (value != null) return value;
    value = BackgroundStyleApplicator.getBorderColor(view, LogicalEdge.LEFT);
    if (value != null) return value;
    value = BackgroundStyleApplicator.getBorderColor(view, LogicalEdge.TOP);
    if (value != null) return value;
    value = BackgroundStyleApplicator.getBorderColor(view, LogicalEdge.RIGHT);
    return value != null
            ? value
            : BackgroundStyleApplicator.getBorderColor(view, LogicalEdge.BOTTOM);
  }

  private static float nativeRadius(
          View view,
          BorderRadiusProp corner,
          float referenceSizeDip,
          float fallbackPixels) {
    LengthPercentage radius = BackgroundStyleApplicator.getBorderRadius(view, corner);
    if (radius == null) {
      radius = BackgroundStyleApplicator.getBorderRadius(view, BorderRadiusProp.BORDER_RADIUS);
    }
    return radius != null
            ? PixelUtil.toPixelFromDIP(radius.resolve(referenceSizeDip))
            : fallbackPixels;
  }

  private static ScaleType scaleTypeForImageView(ImageView imageView) {
    ImageView.ScaleType scaleType = imageView.getScaleType();
    if (scaleType == ImageView.ScaleType.CENTER_CROP) return ScaleType.CENTER_CROP;
    if (scaleType == ImageView.ScaleType.CENTER_INSIDE) return ScaleType.CENTER_INSIDE;
    if (scaleType == ImageView.ScaleType.CENTER) return ScaleType.CENTER;
    if (scaleType == ImageView.ScaleType.FIT_CENTER) return ScaleType.FIT_CENTER;
    if (scaleType == ImageView.ScaleType.FIT_START) return ScaleType.FIT_START;
    if (scaleType == ImageView.ScaleType.FIT_END) return ScaleType.FIT_END;
    return ScaleType.FIT_XY;
  }

  int compare(RNSharedElementStyle style) {
    int res = 0;
    if (opacity != style.opacity) res += PROP_OPACITY;
    if (backgroundColor != style.backgroundColor) res += PROP_BACKGROUND_COLOR;
    if (borderColor != style.borderColor) res += PROP_BORDER_COLOR;
    if (borderWidth != style.borderWidth) res += PROP_BORDER_WIDTH;
    if (!borderStyle.equals(style.borderStyle)) res += PROP_BORDER_STYLE;
    if (borderTopLeftRadius != style.borderTopLeftRadius) res += PROP_BORDER_TOPLEFTRADIUS;
    if (borderTopRightRadius != style.borderTopRightRadius) res += PROP_BORDER_TOPRIGHTRADIUS;
    if (borderBottomLeftRadius != style.borderBottomLeftRadius) res += PROP_BORDER_BOTTOMLEFTRADIUS;
    if (borderBottomRightRadius != style.borderBottomRightRadius)
      res += PROP_BORDER_BOTTOMRIGHT_RADIUS;
    if (elevation != style.elevation) res += PROP_ELEVATION;
    if (!RNSharedElementStyle.equalsScaleType(scaleType, style.scaleType)) res += PROP_SCALETYPE;
    return res;
  }

  boolean isVisible() {
    if (opacity <= 0) return false;
    if (elevation > 0) return true;
    return (Color.alpha(backgroundColor) > 0) || (Color.alpha(borderColor) > 0);
  }

  static RectF normalizeLayout(boolean compensateForTransforms, RNSharedElementStyle style, @Size(2) int[] parentOffset) {
    if (style == null) return EMPTY_RECTF;
    return normalizeLayout(compensateForTransforms, style.layout, style, parentOffset);
  }

  static void normalizeLayoutInto(
          RectF out,
          boolean compensateForTransforms,
          RectF layout,
          RNSharedElementStyle style,
          @Size(2) int[] parentOffset,
          Matrix inverseTransform) {
    if (layout == null) {
      out.setEmpty();
      return;
    }
    out.set(layout);
    if (!compensateForTransforms || style == null) return;

    out.offset(-parentOffset[0], -parentOffset[1]);
    inverseTransform.reset();
    if (style.ancestorTransform.invert(inverseTransform)) inverseTransform.mapRect(out);
    out.offset(parentOffset[0], parentOffset[1]);
  }

  static RectF normalizeLayout(boolean compensateForTransforms, RectF layout, RNSharedElementStyle style, @Size(2) int[] parentOffset) {
    if (layout == null) return EMPTY_RECTF;

    // Compensate for any transforms that have been applied to the scene by the
    // navigator. For instance, a navigator may translate the scene to the right,
    // outside of the screen, in order to show it using a slide animation.
    // In such a case, remove that transform in order to obtain the "real"
    // size and position on the screen.
    if (compensateForTransforms && (style != null)) {
      RectF normalizedLayout = new RectF(layout);
      normalizedLayout.offset(-parentOffset[0], -parentOffset[1]);
      Matrix transform = new Matrix();
      style.ancestorTransform.invert(transform);
      transform.mapRect(normalizedLayout);
      normalizedLayout.offset(parentOffset[0], parentOffset[1]);
      return normalizedLayout;
    } 
    return layout;
  }

  static boolean equalsScaleType(ScaleType scaleType1, ScaleType scaleType2) {
    return scaleType1 == scaleType2;
  }

  static int getInterpolatedColor(int color1, int color2, float position) {
    int redA = Color.red(color1);
    int greenA = Color.green(color1);
    int blueA = Color.blue(color1);
    int alphaA = Color.alpha(color1);
    int redB = Color.red(color2);
    int greenB = Color.green(color2);
    int blueB = Color.blue(color2);
    int alphaB = Color.alpha(color2);
    return Color.argb(
            (int) (alphaA + ((alphaB - alphaA) * position)),
            (int) (redA + ((redB - redA) * position)),
            (int) (greenA + ((greenB - greenA) * position)),
            (int) (blueA + ((blueB - blueA) * position))
    );
  }

  static RNSharedElementStyle getInterpolatedStyleInto(
          RNSharedElementStyle result,
          RNSharedElementStyle style1,
          RNSharedElementStyle style2,
          float position
  ) {
    // Content aspect geometry is evaluated separately from immutable endpoint modes. The
    // renderer never asks an interpolated Fresco ScaleType to mutate a live hierarchy.
    result.scaleType = position < 0.5f ? style1.scaleType : style2.scaleType;
    result.opacity = style1.opacity + ((style2.opacity - style1.opacity) * position);
    result.backgroundColor = RNSharedElementStyle.getInterpolatedColor(style1.backgroundColor, style2.backgroundColor, position);
    result.borderTopLeftRadius = style1.borderTopLeftRadius + ((style2.borderTopLeftRadius - style1.borderTopLeftRadius) * position);
    result.borderTopRightRadius = style1.borderTopRightRadius + ((style2.borderTopRightRadius - style1.borderTopRightRadius) * position);
    result.borderBottomLeftRadius = style1.borderBottomLeftRadius + ((style2.borderBottomLeftRadius - style1.borderBottomLeftRadius) * position);
    result.borderBottomRightRadius = style1.borderBottomRightRadius + ((style2.borderBottomRightRadius - style1.borderBottomRightRadius) * position);
    result.borderWidth = style1.borderWidth + ((style2.borderWidth - style1.borderWidth) * position);
    result.borderColor = RNSharedElementStyle.getInterpolatedColor(style1.borderColor, style2.borderColor, position);
    result.borderStyle = style1.borderStyle;
    result.elevation = style1.elevation + ((style2.elevation - style1.elevation) * position);
    return result;
  }

  static Matrix getAbsoluteViewTransform(View view) {
    Matrix matrix = new Matrix(view.getMatrix());
    float[] vals = new float[9];
    matrix.getValues(vals);

    float[] vals2 = new float[9];
    ViewParent parentView = view.getParent();

    while (parentView instanceof View && parentView != null) {
      Matrix parentMatrix = ((View) parentView).getMatrix();
      parentMatrix.getValues(vals2);

      //vals[Matrix.MPERSP_0] *= vals2[Matrix.MPERSP_0];
      //vals[Matrix.MPERSP_1] *= vals2[Matrix.MPERSP_1];
      //vals[Matrix.MPERSP_2] *= vals2[Matrix.MPERSP_3];
      vals[Matrix.MSCALE_X] *= vals2[Matrix.MSCALE_X];
      vals[Matrix.MSCALE_Y] *= vals2[Matrix.MSCALE_Y];
      vals[Matrix.MSKEW_X] += vals2[Matrix.MSKEW_X];
      vals[Matrix.MSKEW_Y] += vals2[Matrix.MSKEW_Y];
      vals[Matrix.MTRANS_X] += vals2[Matrix.MTRANS_X];
      vals[Matrix.MTRANS_Y] += vals2[Matrix.MTRANS_Y];

      parentView = parentView.getParent();
    }
    if (parentView == null) {
      return null;
    }
    matrix.setValues(vals);
    return matrix;
  }

  static float getAncestorVisibility(View view, RNSharedElementStyle style) {
    RectF rect = new RectF();
    getLayoutOnScreen(view, rect);
    RectF intersection = new RectF();
    if (!intersection.setIntersect(rect, style.ancestorLayout)) return 0.0f;
    float superVolume = rect.width() * rect.height();
    float intersectionVolume = intersection.width() * intersection.height();
    float ancestorVolume = style.ancestorLayout.width() * style.ancestorLayout.height();
    return (intersectionVolume / superVolume) * (intersectionVolume / ancestorVolume);
  }

  static void getLayoutOnScreen(View view, RectF output)  {
    output.set(0.0f, 0.0f, view.getWidth(), view.getHeight());
    view.getMatrix().mapRect(output);
    output.offset(view.getLeft(), view.getTop());

    ViewParent viewParent = view.getParent();
    while (viewParent instanceof View) {
      view = (View) viewParent;

      output.offset(-view.getScrollX(), -view.getScrollY());
      view.getMatrix().mapRect(output);
      output.offset(view.getLeft(), view.getTop());

      viewParent = view.getParent();
    }
  }
}
