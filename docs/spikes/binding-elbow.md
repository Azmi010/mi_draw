# Spike S0.12: Arrow Binding & Elbow Arrow Routing Algorithms

- **Status:** Completed
- **Date:** 2026-11-27
- **Reference Version:** `@excalidraw/excalidraw@0.18.1` (`v0.18.1`, commit `a2ec2889`)
- **Goal:** Study Excalidraw's binding (`binding.ts`, `heading.ts`, `distance.ts`, `collision.ts`) and orthogonal elbow arrow routing/editing (`elbowArrow.ts`, `Shape.ts`, `linearElementEditor.ts`, `mutateElement.ts`) algorithms, verify core math via a pure-Dart prototype against Node `v0.18.1`, and break down `T3.01`–`T3.05` into actionable 1–3 day tasks.

---

## 1. Upstream Module Inventory & `mi_draw` Layer Mapping

| Upstream File (`v0.18.1`) | LOC | Responsibility | Target Layer in `mi_draw` |
|---|---:|---|---|
| `element/binding.ts` | 2,261 | `PointBinding` (`focus`, `gap`), `FixedPointBinding`, target hit-test, `updateBoundElements`, `BoundElement` / `BindableElement` cleanup | `lib/src/core/binding/` |
| `element/elbowArrow.ts` | 2,280 | `updateElbowArrowPoints`, dynamic AABBs, non-uniform grid + A*, `fixedSegments` move/release/endpoint drag | `lib/src/core/arrow/` |
| `element/heading.ts` | 202 | Cardinal headings (`[1,0]`, `[0,1]`, `[-1,0]`, `[0,-1]`), search cones (`headingForPointFromElement`) | `lib/src/core/arrow/` |
| `element/distance.ts` | 123 | `distanceToBindableElement` (deconstructed sides + cubic bezier corners + ellipse Newton solver) | `lib/src/core/geometry/` |
| `element/collision.ts` (L159–312) | ~155 | `intersectElementWithLineSegment` (with `offset = gap`) | `lib/src/core/geometry/` |
| `binaryheap.ts` | 105 | Min-heap with `rescoreElement` for A* open set | `lib/src/core/math/` or `core/arrow/` |
| `scene/Shape.ts` (L432–603) | ~170 | `generateElbowArrowShape(points, radius = 16)` (`M / L / Q` SVG path fed into rough) | `lib/src/core/arrow/` → `render/` |
| `element/flowchart.ts` | 715 | Keyboard flowchart node creation/navigation (uses `elbowArrow` + `heading`; optional UI helper) | `lib/src/editor/` (post-`T3.05` optional) |

> **Pure-Dart Isolation (`T0.04`):** All algorithms in `binding.ts`, `elbowArrow.ts`, `heading.ts`, `distance.ts`, `collision.ts`, and `generateElbowArrowShape` operate solely on `Point` / `Bounds` / `Bezier` primitives and need **zero** `package:flutter` or `dart:ui` imports.

---

## 2. Algorithm 1: Simple Arrow Binding (`T3.01`–`T3.03`)

### 2.1 Data Model (`PointBinding`)
Non-elbow arrows store `startBinding` and `endBinding` as `{ elementId, focus, gap }` (`types.ts:279`), and bindable shapes maintain `boundElements: [{ id, type: "arrow" | "text" }]`.
- **`focus` ∈ `[-1, 1]`**: Signed normalized offset along the shape's diagonal/axis ratio (`0` = aim straight at shape center; `±1` = aim at a corner/vertex tangent).
- **`gap` ≥ `1`**: Euclidean distance from the arrow endpoint to the bindable shape's outline (`Math.max(1, distanceToBindableElement(target, edgePoint))`), clamped if `gap > maxBindingGap` to `BINDING_HIGHLIGHT_THICKNESS (10) + BINDING_HIGHLIGHT_OFFSET (4) = 14`.

### 2.2 Target Detection (`getHoveredElementForBinding` & `bindingBorderTest`)
1. **`maxBindingGap(el, w, h, zoom)`** (`binding.ts:1573`):
   - `zoomValue = zoom < 1 ? zoom : 1`
   - `shapeRatio = el.type == "diamond" ? 1 / sqrt(2) : 1`
   - `smallerDimension = shapeRatio * min(w, h)`
   - `threshold = max(16, min(0.25 * smallerDimension, 32), 10 / zoomValue + 4)`
2. **Fallthrough (`isBindingFallthroughEnabled`)**: Shapes with `fillStyle !== "solid"` or transparent `backgroundColor` only bind on their **outline** (`isPointOnShape(point, shape, threshold)`), allowing arrows to pass through hollow shapes and bind to inner elements unless `fullShape == true` (which also checks `pointInsideBounds(p, aabb)`). Frame elements always disable `fullShape` snapping so children inside frames remain bindable (`binding.ts:599`).
3. **Same-target guard**: 2-point arrows (`points.length < 3`) cannot bind both `start` and `end` to the same element (`start` wins); 3+ point arrows can (`binding.ts:190`).
4. **Endpoint vs Shaft drag**:
   - Dragging an endpoint recomputes eligible binding at that endpoint (`getElligibleElementForBindingElement`). For simple arrows, dragging one endpoint *also* refreshes `focus`/`gap` on the non-dragged bound end (`binding.ts:278`).
   - Dragging the shaft/interior joints preserves existing bindings if endpoints remain within `bindingBorderTest` (`getOriginalBindingsIfStillCloseToArrowEnds`); elbow arrows instead keep `["keep", "keep"]` (in fact `dragElements.ts:38` blocks dragging a single bound elbow arrow by its shaft).

### 2.3 Computing `focus` (`determineFocusDistance`, `binding.ts:1599`)
Given `a = adjacentPoint` (point `1` or `points.length - 2`) and `b = edgePoint`:
1. Rotate `a` and `b` around shape `center` by `-element.angle` (`rotatedA`, `rotatedB`).
2. Compute orientation sign: `sign = -Math.sign(cross(rotatedB - a, rotatedB - center))` *(see Quirk #1 in Section 7)*.
3. Cast a ray `rotatedInterceptor` from `rotatedB` in direction `normalize(rotatedB - rotatedA)` of length `max(width * 2, height * 2)`.
4. Intersect with the shape's two extended diagonal lines (for rectangles/ellipses/etc.) or two extended axis lines (for diamonds, spanning `-width..2*width` / `-height..2*height`).
5. Normalize `±distance(center, intersection)` by half-diagonal (`hypot(w, h) / 2`) or half-axis (`dist(axis[0], axis[1]) / 2`), and pick the candidate with smaller `|ratio|`.

### 2.4 Resolving Bound Endpoints (`updateBoundElements` & `updateBoundPoint`, `binding.ts:733, 1189`)
When a bound shape moves, resizes, or rotates:
1. If `startBinding` and `endBinding` exist on a 2-point arrow and their bounding boxes do **not** intersect (`!doBoundsIntersect`), Excalidraw updates **both** endpoints (because moving one box changes the approach angle at the other box).
2. `determineFocusPoint(target, focus, adjacentPoint)`:
   - If `focus == 0`, returns `center`.
   - Otherwise scales the 4 corners (or 4 diamond vertices) around `center` by `|focus|`, rotates by `target.angle`, and picks the corner/vertex spanning the wedge containing `adjacentPoint` using cross-product half-plane tests (`binding.ts:1795–1865`).
3. If `gap == 0`, the new endpoint is `focusPoint`. Otherwise, cast a ray from `adjacentPoint` through `focusPoint` of length `dist(adj, edge) + dist(adj, center) + 2 * max(w, h)` and call `intersectElementWithLineSegment(target, ray, gap)`:
   - `> 1` intersections (adjacent point is outside `target + gap`): pick **closest** intersection to `adjacentPoint`.
   - `1` intersection (adjacent point is inside `target + gap`): return `focusPoint`.
   - `0` intersections: keep `edgePoint`.
4. **Resizing gap adjustment**: `maybeCalculateNewGapWhenScaling` scales `gap` by `min(newW / oldW, newH / oldH)` clamped to `[1, maxBindingGap(el, newW, newH)]`.

---

## 3. Algorithm 2: Elbow Arrow Fixed-Point Binding & Heading (`T3.01`, `T3.04`)

Elbow arrows (`elbowed: true`) always have `angle = 0` (`mutateElement.ts:53`) and use **`FixedPointBinding`**: `{ elementId, fixedPoint: [rx, ry], focus: 0, gap: 0 }`.

1. **Corner Avoidance (`avoidRectangularCorner`, `binding.ts:1025`)**: For rectanguloid shapes, if pointer is outside one of the 4 diagonal corner quadrants, snap it onto the nearest edge extension at distance `FIXED_BINDING_DISTANCE = 5`.
2. **Outline Snapping (`bindPointToSnapToElementOutline`, `binding.ts:924`)**:
   - Cast ray from `aabb.center` through `p` to find outline `intersection`.
   - Let `ratio = round(dist(p, center) / max(dist(intersection, center), PRECISION), 6)`.
   - If `ratio > 0.9`: snap to `±FIXED_BINDING_DISTANCE (5)` along `normalize(p - intersection)` from `intersection` (unless `dist(p, center) - dist(intersection, center) > 5` or `p` is within `PRECISION` of `intersection`, in which case keep `p`).
   - Otherwise (`ratio <= 0.9`, deep inside shape): snap to the midpoint of the cardinal face (`headingToMidBindPoint`) with a `±0.1 px` tie-break offset.
3. **Midpoint Snapping (`snapToMid`, `binding.ts:1123`)**: During interactive drag (`isDragging: true`), points within `clamp(0.05 * dim, 5, 80)` of the horizontal/vertical centerline snap to `edge ± 5 px`.
4. **Fixed-Point Ratio & Normalization (`calculateFixedPointForElbowArrowBinding`, `normalizeFixedPoint`, `binding.ts:1325, 2246`)**:
   - Rotate `snappedPoint` by `-element.angle` around shape center and express as `[(x - el.x)/el.width, (y - el.y)/el.height]`.
   - **Critical rule**: Any component within `0.0001` of `0.5` is coerced to **`0.5001`** (`normalizeFixedPoint`) so floating-point noise never flips cardinal headings across the `45°` cone boundary!
5. **Resize re-snap (`getGlobalPoint`, `elbowArrow.ts:2214`)**: When reading a bound endpoint, recompute `global = getGlobalFixedPointForBindableElement(fixedPoint, el)`. If `|distanceToBindableElement(el, global) - 5.0| > 0.01` (e.g., after non-uniform shape resize), re-run `bindPointToSnapToElementOutline`.
6. **Cardinal Heading (`headingForPointFromElement`, `heading.ts:77`)**:
   - Unbound endpoint: `vectorToHeading(otherPoint - p)`.
   - Bound endpoint: `aabbForElement(el)` padded by `distanceToBindableElement(el, p)`, then build 4 search cones (triangles scaled by `SEARCH_CONE_MULTIPLIER = 2` around `aabb.center`). Diamond uses rotated diamond vertices instead of AABB corners *(see Quirk #2 in Section 7)*.

---

## 4. Algorithm 3: Non-Uniform Grid & A* Elbow Routing (`T3.04`)

When `fixedSegments` is empty (`elbowArrow.ts:1082`), routing runs:

```
getElbowArrowData -> routeElbowArrow (calculateGrid + astar)
  -> removeElbowArrowShortSegments -> getElbowArrowCornerPoints
  -> normalizeArrowElementUpdate -> generateElbowArrowShape(points, 16)
```

### 4.1 Dynamic AABBs & Dongles (`getElbowArrowData`, `generateDynamicAABBs`, `elbowArrow.ts:1173, 1627`)
1. **Arrowhead clearance**: Each bound shape's AABB is padded along its exit `heading` by `FIXED_BINDING_DISTANCE * 6 = 30` if an arrowhead exists on that end, or `FIXED_BINDING_DISTANCE * 2 = 10` otherwise, and `1 px` on the other 3 sides (`startElementBounds`, `endElementBounds`).
2. **Overlap check (`boundsOverlap`)**: Tests if `startGlobalPoint` falls inside `end` expanded by `BASE_PADDING = 40`, or vice versa.
   - If overlapping: `dynamicAABBs` collapse around `2×2` point bounds (`startPointBounds`/`endPointBounds`) padded by `40` only along the heading direction (`side = 0`), with `disableSideHack = true`.
   - If non-overlapping: `dynamicAABBs` expand each element's bounds up to the midpoint between facing shapes (or `common` bounds) plus `BASE_PADDING` (`head = 40 - clearance`, `side = 40`). If the two boxes still overlap on both X and Y (`sideHack`), they are split cleanly along the midpoint `cX` or `cY` chosen via a `vectorCross` diagonal test (`elbowArrow.ts:1706–1800`) so the two dynamic AABBs touch without overlapping.
3. **Dongles (`getDonglePosition`, `elbowArrow.ts:1869`)**: Project `startGlobalPoint` / `endGlobalPoint` along `startHeading` / `endHeading` onto the boundary of `dynamicAABBs[0]` / `dynamicAABBs[1]`. These are the A* start and end nodes.

### 4.2 Non-Uniform Grid (`calculateGrid`, `elbowArrow.ts:1812`)
Collect unique X coordinates into `horizontal` and unique Y coordinates into `vertical` from:
- `startDongle.y` (if `startHeading` horizontal) else `startDongle.x`
- `endDongle.y` (if `endHeading` horizontal) else `endDongle.x`
- All 4 edges of `dynamicAABBs[0]`, `dynamicAABBs[1]`, and `commonBounds`.
Sort both sets; every `(x, y)` intersection is a grid node (`row × col`, typically `~6×6` to `8×8`).

### 4.3 Modified A* Search (`astar`, `elbowArrow.ts:1496`)
- `bendMultiplier = manhattanDistance(startDongle, endDongle)`.
- For each 4-neighbor `(UP, RIGHT, DOWN, LEFT)`:
  1. **Obstacle check**: Compute midpoint `halfPoint = (current + neighbor) / 2`. Skip if `pointInsideBounds(halfPoint, aabb)` for any `aabb` in `dynamicAABBs` (disabled when `dongleOverlap` is true).
  2. **No-reverse / no-entry constraint**: Skip if `neighborHeading == flipHeading(previousDirection)` or if stepping onto `startDongle`/`endDongle` along `startHeading`/`endHeading` in the forbidden orientation.
  3. **Edge cost `g`**: `current.g + manhattan(current, neighbor) + (directionChange ? bendMultiplier^3 : 0)`. Cubing `bendMultiplier` makes **minimizing bends strictly dominate path length**.
  4. **Heuristic `h`**: `manhattan(neighbor, endDongle) + estimateSegmentCount(neighbor, endDongle, neighborHeading, endHeading) * bendMultiplier^2`. `estimateSegmentCount` (`0..4`) computes exact minimum orthogonal bends required to align both position and exit heading.
- Prepend `startGlobalPoint` and append `endGlobalPoint` to the traced dongle path.

### 4.4 Post-Processing & Rendering
1. `removeElbowArrowShortSegments`: If `points.length >= 4`, drop interior points within `DEDUP_TRESHOLD = 1.0 px` of their predecessor.
2. `getElbowArrowCornerPoints`: Remove collinear intermediate points where consecutive segments share horizontal vs vertical orientation.
3. `normalizeArrowElementUpdate`: Shift origin so `points[0] = [0, 0]`, `x = global[0].x`, `y = global[0].y`, clamp coordinates to `[-1e6, 1e6]`, recompute `width`/`height` via `getSizeFromPoints`.
4. **Corner-rounded path (`Shape.ts:540`)**: `generateElbowArrowShape(points, radius = 16)` converts each 90° corner `points[i]` into `L (trimmed by corner) Q (control = points[i]) (trimmed on next segment)` where `corner = min(16, dist(prev, p)/2, dist(p, next)/2)`, then passes the SVG `d` string to `roughGenerator.path(d, generateRoughOptions(element, true))`.

---

## 5. Algorithm 4: Fixed Segments & Manual Edit (`T3.05`)

`updateElbowArrowPoints` (`elbowArrow.ts:888`) dispatches across **6 branches** in strict order:

1. **Renormalization** (`!updates.points && !updates.fixedSegments && !updates.startBinding && !updates.endBinding`, `handleSegmentRenormalization`, `L103`):
   - Merges consecutive collinear segments, adjusts `fixedSegment.index` / `start`, removes segments shorter than `DEDUP_TRESHOLD (1)`, and drops `fixedSegments` that became first (`index == 1`) or last (`index == points.length - 1`). If none remain, falls back to full A* routing.
2. **No-op short-circuit** (`L1066`): Returns `{}` if bindings and all points are unchanged.
3. **Normal A* route** (`fixedSegments.length === 0`, `L1082`).
4. **Segment Release** (`oldFixedSegments.length > newFixedSegments.length`, `handleSegmentRelease`, `L282`):
   - Triggered on double-clicking a fixed segment (`LinearElementEditor.deleteFixedSegment`).
   - Runs A* on the sub-arrow spanning `[prevFixed.end .. nextFixed.start]` (preserving bindings at ends only if no adjacent fixed segment exists), splices restored points back in, updates subsequent `fixedSegment.index` values, and collapses opposing/collinear turns.
5. **Manual Segment Drag** (`!updates.points`, `handleSegmentMove`, `L462`):
   - Triggered via `LinearElementEditor.handleFixedSegmentMove` when dragging a segment midpoint (`L1725`).
   - Identifies the moved `fixedSegment`, shifts adjacent points orthogonally to stay connected, aligns neighboring `fixedSegment` endpoints if adjacent, and **inserts extra orthogonal segment(s)** (with `BASE_PADDING = 40` or `segmentLength / 2` clearance) if the user drags the very first (`index == 1`) or very last (`index == points.length - 1`) segment of a bound arrow (`L507–555, L636–683`). Clears `startIsSpecial` / `endIsSpecial`.
6. **Resize pass-through** (`updates.points && updates.fixedSegments`, `L1126`): Returns `updates` directly (used by `resizeElements.ts:1465` when rescaling an elbow arrow + its `fixedSegments`).
7. **Endpoint Drag / Bound Shape Move with Fixed Segments** (`handleEndpointDrag`, `L703`):
   - Preserves interior `fixedSegments` coordinates while updating only the 1st/2nd and last/2nd-to-last segments to match moved endpoints.
   - If a bound endpoint's exit heading becomes parallel to the 2nd (or 2nd-to-last) segment (`startIsHorizontal == secondIsHorizontal`), inserts a `BASE_PADDING (40)` dogleg and sets `startIsSpecial = true` (or `endIsSpecial = true`), shifting subsequent `fixedSegment.index` by `+1`; reverts (`-1`) when headings become perpendicular again.

---

## 6. Flowchart Integration (`flowchart.ts`)

`FlowChartCreator` and `FlowChartNavigator` create/navigate rectangular/diamond/ellipse nodes connected by bound elbow arrows via keyboard shortcuts (`Ctrl/Cmd + Arrow`). They sit purely in `editor/` on top of `T3.01` + `T3.04` and are **not required** for `T3.01`–`T3.05` (can be added later in M3/M4 as a convenience editor feature).

---

## 7. Upstream `v0.18.1` Edge-Case Quirks Discovered

Verified directly against Excalidraw `v0.18.1` via `spikes/s12_binding_elbow/oracle_probe.ts`:

1. **`determineFocusDistance` unrotated `a` (`binding.ts:1620`)**: Computes `vectorFromPoint(rotatedB, a)` using **unrotated `a`** instead of `rotatedA`. When `element.angle == 0`, both are identical; when `angle != 0`, `sign` uses unrotated `a`. (Tested in `rotatedFocusQuirk`: `focus = -0.385694607919935`.)
2. **`headingForDiamond` negative degrees (`heading.ts:29`)**: `Math.atan2` returns `[-180°, 180°]` and `radiansToDegrees` does not normalize to `[0, 360)`. Therefore, when a point falls *inside* a diamond's unrotated AABB near the bottom-left or top-left edges, `headingForDiamond(bottom, left)` (`-135° < 45°`) and `headingForDiamond(left, top)` (`-45° < 45°`) both return `HEADING_UP` (`[0, -1]`). Outside the AABB, the fast path (`p.x < el.x`, etc.) prevents this.
3. **`updateBoundElements` gap scaling on both ends (`binding.ts:777–816`)**: When scaling `changedElement` (`newSize` provided), `maybeCalculateNewGapWhenScaling(changedElement, binding, newSize)` is evaluated for **both** `startBinding` and `endBinding` and passed into `updateBoundPoint`, even though only the `changedElement`'s own binding object is persisted back onto the arrow (`binding.ts:839`). Note also `resizeElements.ts:959` mutates `latestElement` *before* calling `updateBoundElements`, so during live single-element UI resize `newWidth / element.width == 1`.
4. **`getDiamondPoints` `+ 1` pixel offset (`bounds.ts:359`)**: `topX = Math.floor(width / 2) + 1` and `rightY = Math.floor(height / 2) + 1`, which shifts `distanceToBindableElement` and `intersectElementWithLineSegment` by up to `~0.7 px` vs exact `width / 2, height / 2`.
5. **Double-mutation needed on `deleteFixedSegment` (`linearElementEditor.ts:1807–1812`)**: Clearing `fixedSegments` to `[]` triggers `handleSegmentRelease` first, and a second empty `mutateElement(el, {}, true)` runs `handleSegmentRenormalization` / full A* cleanup.

---

## 8. Prototype & Verification Results

- **Node Reference Generator:** `spikes/s12_binding_elbow/oracle_probe.ts` + `spikes/s12_binding_elbow/generate_reference.mjs` (bundles Excalidraw `v0.18.1` via `esbuild` and executes upstream modules directly in Node) → `spikes/s12_binding_elbow/reference.json`.
- **Pure-Dart Prototype:** `spikes/s12_binding_elbow/binding_elbow.dart` + `spikes/s12_binding_elbow/compare_reference.dart` (zero Flutter / `dart:ui` imports).
- **Result (`dart spikes/s12_binding_elbow/compare_reference.dart`):** **`118 / 118` checks passed, `0` failed** (`tol <= 1e-6` for coordinates/points, `1e-2` for rotated diamond bezier solver, exact heading & SVG path match for `10_arrows_elbow_bound.excalidraw`).

---

## 9. Task Breakdown for M3 (`T3.01`–`T3.05`)

All tasks below live in `lib/src/core/` (pure Dart) unless explicitly noted for `render/` or `editor/`. Each task is scoped to **1–3 workdays**.

### T3.01 — Arrow Binding Model, Focus/Gap, FixedPoint & Target Detection
- **Files:** `lib/src/core/binding/binding_model.dart`, `lib/src/core/binding/target_detection.dart`, `lib/src/core/binding/focus_gap.dart`, `lib/src/core/binding/fixed_point.dart`
- **Scope:**
  - Data types: `PointBinding`, `FixedPointBinding`, `FixedSegment`, `BoundElement` alignment with M1 serialization (`T1.03`).
  - Geometry prerequisites in `core/geometry/`: `distanceToBindableElement` (rectanguloid, rounded rect/diamond with `getDiamondPoints` `+1` parity, ellipse Newton solver) and `intersectElementWithLineSegment`.
  - Target detection: `maxBindingGap`, `isBindingFallthroughEnabled`, `bindingBorderTest`, `getHoveredElementForBinding`, `isLinearElementSimpleAndAlreadyBoundOnOppositeEdge`.
  - Simple binding calculation: `determineFocusDistance`, `calculateFocusAndGap`, `normalizePointBinding`.
  - Elbow fixed-point calculation: `avoidRectangularCorner`, `snapToMid`, `bindPointToSnapToElementOutline`, `normalizeFixedPoint` (`0.5 → 0.5001`), `calculateFixedPointForElbowArrowBinding`.
  - Integrate binding highlight feedback in `editor/` when drawing/hovering over bindable elements.
- **DoD:** Unit tests match `spikes/s12_binding_elbow/reference.json` for `rect`, `diamond`, `ellipse`, rotated shapes, fallthrough vs solid shapes, and same-target 2-point vs 3-point guard; drawing an arrow in `editor/` binds endpoints on pointer up.

### T3.02 — Bound Arrow Tracking on Target Move, Resize, Rotate, Duplicate & Delete
- **Files:** `lib/src/core/binding/binding_updater.dart`, `lib/src/core/binding/binding_lifecycle.dart`
- **Scope:**
  - `determineFocusPoint` and `updateBoundPoint` (for both `PointBinding` and `FixedPointBinding`).
  - `updateBoundElements` with `simultaneouslyUpdated`, `!doBoundsIntersect` dual-end update, and `maybeCalculateNewGapWhenScaling`.
  - `bindOrUnbindLinearElements` (distinguishing endpoint drag vs shaft/joint drag, including `elbowed` shaft-drag lock).
  - `fixBindingsAfterDuplication` (copy/paste, duplicate, alt-drag) and `fixBindingsAfterDeletion` (`BoundElement.unbindAffected` / `BindableElement.unbindAffected`).
  - Hook into M2 move, resize, rotate, duplicate, and delete commands in `editor/`.
- **DoD:** Unit tests pass for move, resize, and rotation of bound `rect`, `diamond`, and `ellipse`; deleting or duplicating bound elements leaves zero dangling `boundElements` or `startBinding`/`endBinding` references.

### T3.03 — Sharp & Round Arrow Routing (`points` + Rough Path Integration)
- **Files:** `lib/src/core/arrow/linear_routing.dart` (plus `lib/src/render/` integration with M1 `Shape`)
- **Scope:**
  - Verify and unify bound multi-point and 2-point routing for `roundness == null` (`sharp`, `linearPath`/`polygon`) and `roundness != null` (`round`, `curve`), ensuring bound endpoints update cleanly during live drag and committed edits (`T3.01` + `T3.02`).
  - Verify `getArrowheadPoints` tangent calculation at `t = 0.3` on rough cubic curves (`Shape.ts` / `bounds.ts:572`) when endpoints move via binding.
- **DoD:** Geometry golden tests pass against `test/fixtures/oracle/08_arrows_arrowheads.oracle.json` and `09_arrows_bound_simple.oracle.json` (and dynamic bound-move cases).

### T3.04 — Elbow Arrow Part 1: Heading, Dynamic AABBs, Non-Uniform Grid & A* Router
- **Files:** `lib/src/core/arrow/heading.dart`, `lib/src/core/arrow/min_heap.dart`, `lib/src/core/arrow/elbow_router.dart`, `lib/src/core/arrow/elbow_shape.dart`
- **Scope:**
  - Port `heading.ts` (`HEADING_*`, `vectorToHeading`, `headingForPointFromElement`, `headingForDiamond`, `flipHeading`).
  - Port `BinaryHeap<T>` with `rescore`.
  - Implement `getElbowArrowData` (`BASE_PADDING = 40`, arrowhead clearance `30`/`10`, `boundsOverlap`, `generateDynamicAABBs` + diagonal `sideHack`, `getDonglePosition`).
  - Implement `calculateGrid`, `astar` (`bendMultiplier = m_dist`, `bendMultiplier^3` turn cost, `estimateSegmentCount`, reverse/entry prohibitions), `removeElbowArrowShortSegments` (`DEDUP_TRESHOLD = 1`), `getElbowArrowCornerPoints`, and `normalizeArrowElementUpdate`.
  - Implement `generateElbowArrowShape(points, radius = 16)` in `core/arrow/` feeding `roughGenerator.path(...)` in `render/`.
  - Wire elbow mode toggle in `editor/` arrow tool (`elbowed: true`, `angle = 0`).
- **DoD:** Geometry golden tests pass on `test/fixtures/10_arrows_elbow_bound.excalidraw` and all A* routing scenarios (unbound, bound, rotated 40°, U-turn, close overlap) against Excalidraw `v0.18.1`.

### T3.05 — Elbow Arrow Part 2: `fixedSegments`, Special Endpoints & Manual Segment Editing
- **Files:** `lib/src/core/arrow/elbow_segments.dart`, `lib/src/editor/tools/elbow_segment_editor.dart`
- **Scope:**
  - Implement the remaining `updateElbowArrowPoints` branches:
    - `handleSegmentMove` (including first/last bound segment `BASE_PADDING` dogleg insertion & adjacent `fixedSegment` alignment)
    - `handleEndpointDrag` (including `startIsSpecial` / `endIsSpecial` toggling & `fixedSegment.index` shifting)
    - `handleSegmentRelease` (sub-arrow A* re-routing & splice)
    - `handleSegmentRenormalization` (collinear & `< 1 px` segment collapse)
    - Resize pass-through (`resizeElements` rescaling `fixedSegments`)
  - Editor UI in `editor/`: render midpoint handles on orthogonal segments, highlight fixed segments vs free segments (`interactiveScene.ts:538`), drag-to-fix segment, and double-click/action to release fixed segment.
- **DoD:** Unit & widget tests reproduce all `elbowArrow.test.tsx` behaviors (middle segment drag, bound first/last segment drag, bound shape move toggling `startIsSpecial`/`endIsSpecial`, double-click release, and round-trip persistence of `fixedSegments`, `startIsSpecial`, `endIsSpecial`).
