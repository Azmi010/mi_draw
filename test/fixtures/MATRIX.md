# Corpus Coverage Matrix (`test/fixtures/`)

Reference corpus of **36 `.excalidraw` scenes** and **1 `.excalidrawlib` library** for round-trip, oracle geometry, and export validation against Excalidraw `v0.18.1`.

## Coverage Summary

| Category | Covered Dimensions | Fixture Files |
|---|---|---|
| **Element types** | `rectangle`, `ellipse`, `diamond`, `line`, `arrow`, `freedraw`, `text`, `image`, `frame`, `embeddable`, `iframe`, `magicframe`, legacy `draw` | `02`–`17`, `22`, `24`, `27` |
| **Fills & strokes** | `solid`, `hachure`, `cross-hatch`, `zigzag`; `strokeWidth` `1/2/4`; `solid/dashed/dotted`; `roughness` `0/1/2`; `opacity`; `roundness` (`null`, `1`, `2`, `3`); closed loops | `02`–`07`, `11` |
| **Arrows & binding** | All 12 arrowhead variants, bound arrows (`startBinding`/`endBinding`, `focus`, `gap`), elbow arrows (`elbowed`, `fixedSegments`, `fixedPoint`), arrow labels | `08`–`10`, `15`, `27`, `28` |
| **Text & fonts** | `Excalifont` (5), `Nunito` (6), `Lilita One` (7), `Comic Shanns` (8), legacy `Virgil` (1), `Helvetica` (2), `Cascadia` (3); alignment; wrapping; container labels; Indonesian, CJK, emoji, RTL; empty text | `13`–`15`, `24`, `30`, `31` |
| **Images** | Embedded PNG & SVG `dataURL` in `files`, `crop` metadata, deleted reference handling | `16`, `20` |
| **Structure & state** | `frame` + clipping, nested `groupIds`, fractional `index` z-order, `isDeleted`, `locked`, `link`, `customData` + unknown fields, dark theme + grid | `17`–`23`, `27`, `28` |
| **Schema versions & edge cases** | Empty scene, `version: 1` (`strokeSharpness`, `boundElementIds`, `"font"`), non-zero linear origin, single-point arrow, negative coords, rotations, 1×1 / zero-width / 200-element stress | `01`, `24`–`26`, `30`, `32` |
| **Library** | `.excalidrawlib` v2 item + scene instances | `29`, `library_basic.excalidrawlib` |

## File Matrix

| # | File | Element Types | Key Features / Edge Cases Tested |
|---:|---|---|---|
| 01 | `01_empty_scene.excalidraw` | — | Empty `elements: []`, `files: {}`, default `appState` |
| 02 | `02_rectangles_basic.excalidraw` | `rectangle` | Sharp, adaptive roundness (`3`), legacy roundness (`1`), rotated |
| 03 | `03_ellipses_basic.excalidraw` | `ellipse` | Circle, wide, tall rotated ellipse |
| 04 | `04_diamonds_basic.excalidraw` | `diamond` | Sharp, roundness (`2`), rotated |
| 05 | `05_fills_all_styles.excalidraw` | `rectangle`, `ellipse`, `diamond`, `line` | `solid`, `hachure`, `cross-hatch`, `zigzag`, closed-loop line fill |
| 06 | `06_strokes_and_roughness.excalidraw` | `rectangle` | `strokeWidth` 1/2/4, `solid`/`dashed`/`dotted`, `roughness` 0/1/2, `opacity`, `<15px` roughness adjustment |
| 07 | `07_lines_multi_point.excalidraw` | `line` | 2-point, multi-point sharp, curved (`roundness: 2`) |
| 08 | `08_arrows_arrowheads.excalidraw` | `arrow` | All 12 arrowhead styles (`arrow`, `bar`, `dot`, `circle*`, `triangle*`, `diamond*`, `crowfoot_*`) |
| 09 | `09_arrows_bound_simple.excalidraw` | `rectangle`, `ellipse`, `diamond`, `arrow` | `startBinding`, `endBinding`, `focus`, `gap`, `boundElements` |
| 10 | `10_arrows_elbow_bound.excalidraw` | `rectangle`, `arrow` | `elbowed: true`, `fixedPoint`, `fixedSegments` |
| 11 | `11_freedraw_simulated_pressure.excalidraw` | `freedraw` | `simulatePressure: true`, open stroke & closed loop with fill |
| 12 | `12_freedraw_real_pressure.excalidraw` | `freedraw` | `simulatePressure: false`, explicit `pressures[]` |
| 13 | `13_text_fonts_and_align.excalidraw` | `text` | Font families `1,2,3,5,6,7,8`, `left`/`center`/`right`, rotated text |
| 14 | `14_text_wrapping_and_cjk.excalidraw` | `text` | `autoResize: false`, Indonesian multiline, CJK, emoji |
| 15 | `15_text_containers_and_arrow_labels.excalidraw` | `rectangle`, `diamond`, `arrow`, `text` | `containerId`, `verticalAlign: middle`, arrow labels |
| 16 | `16_images_embedded_png_svg.excalidraw` | `image` | Embedded PNG & SVG `dataURL` in `files`, `crop` rect |
| 17 | `17_frames_and_clipping.excalidraw` | `frame`, `rectangle`, `ellipse` | `frameId`, frame title, child overflowing frame bounds |
| 18 | `18_groups_nested.excalidraw` | `rectangle`, `ellipse`, `text` | Nested `groupIds` (`["g-inner", "g-outer"]`) |
| 19 | `19_zorder_fractional_indices.excalidraw` | `rectangle` | Out-of-order array with fractional `index` (`a0`, `a0V`, `a2`) |
| 20 | `20_deleted_and_locked_elements.excalidraw` | `rectangle` | `isDeleted: true`, `locked: true` |
| 21 | `21_links_and_custom_data.excalidraw` | `rectangle` | `link`, `customData`, unknown element/appState properties |
| 22 | `22_unrendered_embeddable_iframe_magicframe.excalidraw` | `rectangle`, `embeddable`, `iframe`, `magicframe` | Unrendered types preserved on round-trip |
| 23 | `23_dark_theme_and_grid.excalidraw` | `rectangle`, `text` | `theme: dark`, `exportWithDarkMode: true`, `gridSize`, `gridStep` |
| 24 | `24_legacy_v1_stroke_sharpness.excalidraw` | `rectangle`, `draw`, `text` | Legacy `version: 1`, `strokeSharpness`, `boundElementIds`, `"font"` string, `type: "draw"` |
| 25 | `25_legacy_non_zero_linear_origin.excalidraw` | `line`, `arrow` | Non-zero `points[0]`, single-point legacy arrow |
| 26 | `26_rotations_and_negative_coords.excalidraw` | `rectangle`, `diamond`, `ellipse` | Negative `x, y`, positive/negative/pi angles |
| 27 | `27_flowchart_complex.excalidraw` | `frame`, `ellipse`, `diamond`, `rectangle`, `arrow`, `text` | Combined flowchart in frame with labels & bindings |
| 28 | `28_architecture_diagram.excalidraw` | `rectangle`, `arrow` | Groups, mixed fills, dashed/dotted connectors |
| 29 | `29_library_items_in_scene.excalidraw` | `rectangle`, `ellipse` | Grouped elements instantiated from `library_basic.excalidrawlib` |
| 30 | `30_extreme_sizes_and_edge_cases.excalidraw` | `rectangle`, `line`, `text` | 1×1 element, zero-width/height lines, large coords, empty text |
| 31 | `31_unicode_rtl_and_multiline.excalidraw` | `text` | RTL Arabic + LTR mixed text, Unicode math/quotes/XML chars |
| 32 | `32_stress_200_elements.excalidraw` | `rectangle`, `ellipse`, `diamond`, `line`, `text` | 200 mixed elements batch stress fixture |
| 33 | `33_arrow_elbow_segments_and_labels.excalidraw` | `rectangle`, `diamond`, `arrow` | Elbow arrow with `fixedSegments`, mixed arrowheads (`bar`/`triangle`/`dot`/`diamond`), dashed curve arrow |
| 34 | `34_frames_nested_groups_and_zorder.excalidraw` | `frame`, `rectangle`, `ellipse`, `diamond` | Multiple frames with nested `groupIds`, cross-group fractional indices, mixed fills & opacity |
| 35 | `35_future_unknown_elements_and_fields.excalidraw` | `rectangle`, `future_chart` | Future unknown element type, unknown `appState` option, custom element property preservation |
| 36 | `36_rotated_multi_shapes_and_dashed_fills.excalidraw` | `rectangle`, `ellipse`, `diamond`, `line` | Rotated negative-coord shapes with `dashed`/`dotted` strokes, all fill patterns, high roughness (`2`) |
| — | `library_basic.excalidrawlib` | `rectangle`, `ellipse` | `.excalidrawlib` v2 library fixture |

## Regenerating Oracle Outputs

```bash
node tool/oracle/oracle.mjs
```
