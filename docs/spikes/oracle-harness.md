# Spike S0.2: Excalidraw Reference Oracle Harness

- **Status:** Completed
- **Date:** 2026-11-26
- **Goal:** Build a reproducible Node oracle harness (`tool/oracle/`) using pinned Excalidraw `v0.18.1` to export per-element path data, bounding boxes, SVG, and PNG outputs readable from Dart.

---

## 1. Architecture & Rationale

### Why `esbuild` from Pinned `v0.18.1` + Headless Chrome (`puppeteer-core`)
1. **Unrounded internal geometry & bounds:** The published `@excalidraw/excalidraw@0.18.1` npm bundle (`dist/prod/index.js`) only exposes public React/export APIs (`exportToSvg`, `exportToCanvas`, `restore`, `getCommonBounds`, `getFreeDrawSvgPath`) and hardcodes `import.meta.env.MODE = "production"`. It does not export `ShapeCache.generateElementShape` (exact unrounded `roughjs` `OpSet` commands), `getElementBounds`, or `getElementAbsoluteCoords`, nor does it emit `data-id` attributes on SVG nodes.
2. **Real browser Canvas2D & SVG engine:** Running `exportToSvg` and `exportToCanvas` in headless Chrome via `puppeteer-core` avoids `jsdom`/`node-canvas` discrepancies (`TextMetrics`, `FontFace`, `Image` dataURL decoding, `roundRect`, `DOMMatrix`, `SVGElement`) and keeps oracle outputs aligned with web Excalidraw.
3. **Local font serving:** `tool/oracle/oracle.mjs` serves `.generated/` (including bundled `.woff2` assets) over an ephemeral `127.0.0.1` HTTP server so Excalidraw's `Fonts.loadElementsFonts` and SVG `@font-face` inlining run locally without external CDN fetches.

---

## 2. Output Schema (`*.oracle.json`)

For each `.excalidraw` input, `tool/oracle/oracle.mjs` writes:
- `<name>.oracle.json`:
  - `oracleVersion`: `1`
  - `excalidrawVersion`: `"0.18.1"`
  - `sceneBounds`: `[minX, minY, maxX, maxY]` from `getCommonBounds`
  - `elements[]`:
    - Metadata: `id`, `type`, `isDeleted`, `seed`, `version`, `x`, `y`, `width`, `height`, `angle`, style properties
    - Bounding boxes: `absoluteCoords` (`[x1, y1, x2, y2, cx, cy]`) and `bounds` (`[minX, minY, maxX, maxY]`)
    - Rough geometry: `drawables[]` (`shape`, `sets[].type`, `sets[].ops[]` with `op` and unrounded `data[]`, plus `svgPathExact` & `svgPathRounded`)
    - Freedraw geometry: `freehand.outline` (`perfect-freehand` polygon points) & `freehand.svgPath`
    - Text metadata: `textInfo`
- `<name>.svg` and `<name>.png`
- `index.json`: corpus manifest

---

## 3. Verification

- Smoke fixture ([tool/oracle/smoke/smoke.excalidraw](../../tool/oracle/smoke/smoke.excalidraw)) covering `rectangle` (hachure, rounded), `ellipse` (rotated, cross-hatch, dashed), `diamond` (zigzag), `arrow` (curved + arrowhead), `freedraw`, `text`, and a deleted element (`isDeleted: true`) ran cleanly via `node tool/oracle/oracle.mjs --input tool/oracle/smoke --out tool/oracle/smoke/out`:
  - `smoke.oracle.json` (145 KB), `smoke.svg` (15 KB with `data-id` and `@font-face`), and `smoke.png` (531×295 RGBA PNG) generated successfully.
- Dart reader ([test/support/oracle_reader.dart](../../test/support/oracle_reader.dart)) and test ([test/oracle_reader_test.dart](../../test/oracle_reader_test.dart)) successfully parse the JSON, SVG, and PNG outputs.

---

## 4. Risks & Follow-ups

- Requires Chrome/Chromium available locally or via `CHROME_PATH` / `PUPPETEER_EXECUTABLE_PATH` (verified with `/Applications/Google Chrome.app` on macOS; CI workflows in M0 should install Chromium or Playwright browser).
- Once `S0.3` assembles the 30+ file corpus in `test/fixtures/`, run `node tool/oracle/oracle.mjs` to generate reference oracle artifacts across the full corpus.
