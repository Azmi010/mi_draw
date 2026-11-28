# mi_draw Excalidraw Oracle Harness (`v0.18.1`)

Node + headless Chrome oracle harness pinned to Excalidraw `v0.18.1` (`a2ec2889babf7d2295469c6d90ebe77fae57df84`).

## Setup

```bash
cd tool/oracle
npm install
npm run prepare-oracle
```

`prepare-oracle` downloads the `v0.18.1` source archive into `.upstream/` (or copies from `EXCALIDRAW_UPSTREAM_DIR` if set) and builds `.generated/oracle-bundle.js` with `esbuild` using `MODE: "test"`.

## Usage

Regenerate all corpus and smoke reference fixtures in a single command (verifying
the pinned Excalidraw `v0.18.1` version):

```bash
dart run tool/regenerate_oracle.dart
```

Or run the underlying Node script directly against `test/fixtures/` (default):

```bash
node tool/oracle/oracle.mjs
```

Or specify custom input/output paths:

```bash
node tool/oracle/oracle.mjs --input tool/oracle/smoke --out tool/oracle/smoke/out
```

Options:
- `--input <path>`: `.excalidraw` file or directory (default: `test/fixtures`)
- `--out <path>`: output directory (default: `<input-dir>/oracle`)
- `--skip-svg`: skip `.svg` export
- `--skip-png`: skip `.png` export
- `--rebuild`: force rebuild of `.generated/oracle-bundle.js`

Requires Chrome/Chromium installed locally (or set `CHROME_PATH` / `PUPPETEER_EXECUTABLE_PATH`).

## Outputs per `.excalidraw` file

- `<name>.oracle.json`: `sceneBounds`, per-element `absoluteCoords` (`[x1, y1, x2, y2, cx, cy]`), `bounds` (`[minX, minY, maxX, maxY]`), unrounded `roughjs` `Drawable` `OpSet` commands (`move`, `bcurveTo`, `lineTo`), SVG `d` strings, `perfect-freehand` outline points + SVG path, and text metadata.
- `<name>.svg`: full Excalidraw `exportToSvg` output with `data-id` attributes and inlined `@font-face` fonts.
- `<name>.png`: full Excalidraw `exportToCanvas` PNG output.
- `index.json`: manifest listing all processed corpus files.
