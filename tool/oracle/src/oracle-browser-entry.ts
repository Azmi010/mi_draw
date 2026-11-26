import rough from "roughjs/bin/rough";
import type { Drawable, OpSet } from "roughjs/bin/core";
import { getStroke, type StrokeOptions } from "perfect-freehand";

import { getDefaultAppState } from "@excalidraw/excalidraw/appState";
import { COLOR_PALETTE } from "@excalidraw/excalidraw/colors";
import { restore } from "@excalidraw/excalidraw/data/restore";
import { getNonDeletedElements } from "@excalidraw/excalidraw/element";
import {
  getCommonBounds,
  getElementAbsoluteCoords,
  getElementBounds,
} from "@excalidraw/excalidraw/element/bounds";
import {
  isFreeDrawElement,
  isTextElement,
} from "@excalidraw/excalidraw/element/typeChecks";
import type {
  ExcalidrawElement,
  ExcalidrawFreeDrawElement,
  NonDeletedExcalidrawElement,
  NonDeletedSceneElementsMap,
} from "@excalidraw/excalidraw/element/types";
import { syncInvalidIndices } from "@excalidraw/excalidraw/fractionalIndex";
import { getFreeDrawSvgPath } from "@excalidraw/excalidraw/renderer/renderElement";
import { ShapeCache } from "@excalidraw/excalidraw/scene/ShapeCache";
import {
  exportToCanvas,
  exportToSvg,
} from "@excalidraw/excalidraw/scene/export";
import { arrayToMap, toBrandedType } from "@excalidraw/excalidraw/utils";
import { Fonts } from "@excalidraw/excalidraw/fonts";
import { MAX_DECIMALS_FOR_SVG_EXPORT } from "@excalidraw/excalidraw/constants";

type SerializedOpSet = {
  type: OpSet["type"];
  ops: Array<{ op: string; data: number[] }>;
  svgPathExact: string;
  svgPathRounded: string;
};

type SerializedDrawable = {
  shape: string;
  sets: SerializedOpSet[];
};

function serializeDrawable(
  drawable: Drawable,
  rsvg: ReturnType<typeof rough.svg>,
): SerializedDrawable {
  return {
    shape: drawable.shape,
    sets: drawable.sets.map((opSet) => ({
      type: opSet.type,
      ops: opSet.ops.map((op) => ({
        op: op.op,
        data: [...op.data],
      })),
      svgPathExact: rsvg.opsToPath(opSet),
      svgPathRounded: rsvg.opsToPath(opSet, MAX_DECIMALS_FOR_SVG_EXPORT),
    })),
  };
}

function getFreeDrawOutline(element: ExcalidrawFreeDrawElement): number[][] {
  const inputPoints = element.simulatePressure
    ? element.points
    : element.points.length
    ? element.points.map(([x, y], i) => [x, y, element.pressures[i]])
    : [[0, 0, 0.5]];

  const options: StrokeOptions = {
    simulatePressure: element.simulatePressure,
    size: element.strokeWidth * 4.25,
    thinning: 0.6,
    smoothing: 0.5,
    streamline: 0.5,
    easing: (t) => Math.sin((t * Math.PI) / 2),
    last: !!element.lastCommittedPoint,
  };

  return getStroke(inputPoints as number[][], options);
}

export type OracleProcessOptions = {
  includeSvg?: boolean;
  includePng?: boolean;
  exportBackground?: boolean;
  exportPadding?: number;
  exportScale?: number;
};

async function processScene(
  rawJsonText: string,
  options: OracleProcessOptions = {},
) {
  ShapeCache.destroy();

  const parsed = JSON.parse(rawJsonText);
  const restored = restore(parsed, null, null);
  const allElements = syncInvalidIndices(restored.elements);
  const nonDeletedElements = getNonDeletedElements(
    allElements,
  ) as readonly NonDeletedExcalidrawElement[];
  const nonDeletedMap = toBrandedType<NonDeletedSceneElementsMap>(
    arrayToMap(nonDeletedElements),
  );
  const allMap = arrayToMap(allElements);

  const appState = {
    ...getDefaultAppState(),
    ...restored.appState,
    offsetTop: 0,
    offsetLeft: 0,
    width: 0,
    height: 0,
  };

  const viewBackgroundColor =
    appState.viewBackgroundColor || COLOR_PALETTE.white;
  const exportBackground =
    options.exportBackground ?? appState.exportBackground ?? true;
  const exportPadding = options.exportPadding ?? 10;
  const exportScale = options.exportScale ?? appState.exportScale ?? 1;

  // Preload fonts referenced by text elements in the scene
  try {
    await Fonts.loadElementsFonts(nonDeletedElements);
  } catch {
    // Fallback gracefully if a deprecated/local font fails to load
  }

  const svgRoot = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  const rsvg = rough.svg(svgRoot);

  const renderConfig = {
    isExporting: true,
    canvasBackgroundColor: viewBackgroundColor,
    embedsValidationStatus: new Map(),
  };

  const sceneBounds =
    nonDeletedElements.length > 0
      ? [...getCommonBounds(nonDeletedElements)]
      : [0, 0, 0, 0];

  const serializedElements = allElements.map((element: ExcalidrawElement) => {
    const mapForElement = element.isDeleted ? allMap : nonDeletedMap;
    const absoluteCoords = [...getElementAbsoluteCoords(element, mapForElement)];
    const bounds = [...getElementBounds(element, mapForElement)];

    let drawables: SerializedDrawable[] = [];
    let freehand: {
      outline: number[][];
      svgPath: string;
    } | null = null;
    let textInfo: Record<string, unknown> | null = null;

    if (!element.isDeleted) {
      const nonDel = element as NonDeletedExcalidrawElement;
      if (nonDel.type === "selection") {
        // Ignore transient selection elements
      } else {
        const shape = ShapeCache.generateElementShape(nonDel, renderConfig);
        if (Array.isArray(shape)) {
          drawables = shape.map((d) => serializeDrawable(d, rsvg));
        } else if (shape !== null) {
          drawables = [serializeDrawable(shape, rsvg)];
        }

        if (isFreeDrawElement(nonDel)) {
          freehand = {
            outline: getFreeDrawOutline(nonDel),
            svgPath: getFreeDrawSvgPath(nonDel),
          };
        }

        if (isTextElement(nonDel)) {
          textInfo = {
            text: nonDel.text,
            originalText: nonDel.originalText,
            fontSize: nonDel.fontSize,
            fontFamily: nonDel.fontFamily,
            lineHeight: nonDel.lineHeight,
            textAlign: nonDel.textAlign,
            verticalAlign: nonDel.verticalAlign,
            containerId: nonDel.containerId,
            autoResize: nonDel.autoResize,
          };
        }
      }
    }

    return {
      id: element.id,
      type: element.type,
      isDeleted: element.isDeleted,
      seed: element.seed,
      version: element.version,
      x: element.x,
      y: element.y,
      width: element.width,
      height: element.height,
      angle: element.angle,
      roundness: element.roundness,
      strokeWidth: element.strokeWidth,
      strokeStyle: element.strokeStyle,
      fillStyle: element.fillStyle,
      roughness: element.roughness,
      absoluteCoords,
      bounds,
      drawables,
      freehand,
      textInfo,
    };
  });

  let svgText: string | null = null;
  if (options.includeSvg !== false) {
    const svgEl = await exportToSvg(
      nonDeletedElements,
      {
        ...appState,
        exportBackground,
        exportPadding,
        exportScale,
        viewBackgroundColor,
      },
      restored.files || {},
    );
    svgText = new XMLSerializer().serializeToString(svgEl);
  }

  let pngDataUrl: string | null = null;
  if (options.includePng !== false) {
    const canvas = await exportToCanvas(
      nonDeletedElements,
      {
        ...appState,
        exportScale,
      },
      restored.files || {},
      {
        exportBackground,
        exportPadding,
        viewBackgroundColor,
      },
    );
    pngDataUrl = canvas.toDataURL("image/png");
  }

  return {
    oracleVersion: 1,
    excalidrawVersion: "0.18.1",
    sceneBounds,
    elementCount: allElements.length,
    nonDeletedCount: nonDeletedElements.length,
    elements: serializedElements,
    svgText,
    pngDataUrl,
  };
}

declare global {
  interface Window {
    __EXCALIDRAW_ORACLE__: {
      excalidrawVersion: string;
      processScene: typeof processScene;
    };
  }
}

window.__EXCALIDRAW_ORACLE__ = {
  excalidrawVersion: "0.18.1",
  processScene,
};
