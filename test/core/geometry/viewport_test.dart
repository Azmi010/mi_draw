import 'package:flutter_test/flutter_test.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('SceneViewport', () {
    test('defaults and AppState conversion', () {
      const viewport = SceneViewport();
      expect(viewport.scrollX, 0.0);
      expect(viewport.scrollY, 0.0);
      expect(viewport.zoom, 1.0);
      expect(viewport.width, 0.0);
      expect(viewport.height, 0.0);

      final appState = AppState(scrollX: -40, scrollY: 25, zoom: 1.5);
      final fromAppState = SceneViewport.fromAppState(
        appState,
        width: 800,
        height: 600,
      );
      expect(fromAppState.scrollX, -40);
      expect(fromAppState.scrollY, 25);
      expect(fromAppState.zoom, 1.5);
      expect(fromAppState.width, 800);
      expect(fromAppState.height, 600);

      final updated = fromAppState.applyToAppState(AppState());
      expect(updated.scrollX, -40);
      expect(updated.scrollY, 25);
      expect(updated.zoom, 1.5);
    });

    test('fromAppState clamps invalid and out-of-range values', () {
      final invalid = SceneViewport.fromAppState(
        AppState(scrollX: double.nan, scrollY: double.infinity, zoom: -5),
      );
      expect(invalid.scrollX, 0.0);
      expect(invalid.scrollY, 0.0);
      expect(invalid.zoom, 1.0);

      final tooSmall = SceneViewport.fromAppState(AppState(zoom: 0.01));
      expect(tooSmall.zoom, SceneViewport.minZoom);

      final tooLarge = SceneViewport.fromAppState(AppState(zoom: 100));
      expect(tooLarge.zoom, SceneViewport.maxZoom);
    });

    test('sceneToViewport and viewportToScene round-trip', () {
      const viewport = SceneViewport(
        scrollX: 50,
        scrollY: -30,
        zoom: 2,
        width: 800,
        height: 600,
      );

      const scenePoint = Point2D(100, 80);
      final screenPoint = viewport.sceneToViewport(scenePoint);
      expect(screenPoint.x, closeTo(300.0, 1e-9));
      expect(screenPoint.y, closeTo(100.0, 1e-9));

      final backToScene = viewport.viewportToScene(screenPoint);
      expect(backToScene.x, closeTo(scenePoint.x, 1e-9));
      expect(backToScene.y, closeTo(scenePoint.y, 1e-9));
    });

    test('matrices match point conversions and are inverses', () {
      const viewport = SceneViewport(
        scrollX: -120,
        scrollY: 45,
        zoom: 0.75,
        width: 1024,
        height: 768,
      );
      const scenePoint = Point2D(240, -60);

      final viaMethod = viewport.sceneToViewport(scenePoint);
      final viaMatrix = viewport.toViewportMatrix.transformPoint(scenePoint);
      expect(viaMatrix.x, closeTo(viaMethod.x, 1e-9));
      expect(viaMatrix.y, closeTo(viaMethod.y, 1e-9));

      final backViaMatrix = viewport.toSceneMatrix.transformPoint(viaMatrix);
      expect(backViaMatrix.x, closeTo(scenePoint.x, 1e-9));
      expect(backViaMatrix.y, closeTo(scenePoint.y, 1e-9));
    });

    test('bounds conversions and visibleSceneBounds', () {
      const viewport = SceneViewport(
        scrollX: 100,
        scrollY: 50,
        zoom: 2,
        width: 400,
        height: 300,
      );

      final visible = viewport.visibleSceneBounds;
      expect(visible.minX, closeTo(-100.0, 1e-9));
      expect(visible.minY, closeTo(-50.0, 1e-9));
      expect(visible.maxX, closeTo(100.0, 1e-9));
      expect(visible.maxY, closeTo(100.0, 1e-9));

      const sceneRect = Bounds(10, 20, 60, 70);
      final screenRect = viewport.sceneBoundsToViewport(sceneRect);
      expect(screenRect.minX, closeTo(220.0, 1e-9));
      expect(screenRect.minY, closeTo(140.0, 1e-9));
      expect(screenRect.maxX, closeTo(320.0, 1e-9));
      expect(screenRect.maxY, closeTo(240.0, 1e-9));

      final roundTrip = viewport.viewportBoundsToScene(screenRect);
      expect(roundTrip.minX, closeTo(sceneRect.minX, 1e-9));
      expect(roundTrip.minY, closeTo(sceneRect.minY, 1e-9));
      expect(roundTrip.maxX, closeTo(sceneRect.maxX, 1e-9));
      expect(roundTrip.maxY, closeTo(sceneRect.maxY, 1e-9));
    });

    test('panBy and scrollBy update scroll offsets', () {
      const viewport = SceneViewport(scrollX: 10, scrollY: 20, zoom: 2);

      final panned = viewport.panBy(const Vector2D(100, -50));
      expect(panned.scrollX, closeTo(60.0, 1e-9));
      expect(panned.scrollY, closeTo(-5.0, 1e-9));
      expect(panned.zoom, 2.0);

      final scrolled = viewport.scrollBy(const Vector2D(-10, 30));
      expect(scrolled.scrollX, closeTo(0.0, 1e-9));
      expect(scrolled.scrollY, closeTo(50.0, 1e-9));
    });

    test('zoomTo keeps focalPoint anchored on the same scene coordinate', () {
      const viewport = SceneViewport(
        scrollX: 40,
        scrollY: -20,
        zoom: 1.5,
        width: 800,
        height: 600,
      );
      const focal = Point2D(250, 180);
      final sceneBefore = viewport.viewportToScene(focal);

      final zoomedIn = viewport.zoomTo(3, focalPoint: focal);
      expect(zoomedIn.zoom, 3.0);
      final screenAfter = zoomedIn.sceneToViewport(sceneBefore);
      expect(screenAfter.x, closeTo(focal.x, 1e-9));
      expect(screenAfter.y, closeTo(focal.y, 1e-9));

      final zoomedOut = zoomedIn.zoomBy(0.25, focalPoint: focal);
      expect(zoomedOut.zoom, 0.75);
      final screenAfterOut = zoomedOut.sceneToViewport(sceneBefore);
      expect(screenAfterOut.x, closeTo(focal.x, 1e-9));
      expect(screenAfterOut.y, closeTo(focal.y, 1e-9));
    });

    test('zoomTo defaults focalPoint to viewport center and clamps bounds', () {
      const viewport = SceneViewport(
        scrollX: 0,
        scrollY: 0,
        width: 800,
        height: 600,
      );
      final centerSceneBefore = viewport.sceneCenter;

      final zoomed = viewport.zoomTo(2);
      expect(zoomed.sceneCenter.x, closeTo(centerSceneBefore.x, 1e-9));
      expect(zoomed.sceneCenter.y, closeTo(centerSceneBefore.y, 1e-9));

      expect(viewport.zoomTo(100).zoom, SceneViewport.maxZoom);
      expect(viewport.zoomTo(0.001).zoom, SceneViewport.minZoom);
      expect(viewport.zoomBy(-2), viewport);
      expect(viewport.zoomBy(double.nan), viewport);
    });

    test('centerOn places target scene point at viewport center', () {
      const viewport = SceneViewport(zoom: 2, width: 800, height: 600);
      const target = Point2D(120, -40);
      final centered = viewport.centerOn(target);
      final mapped = centered.sceneToViewport(target);

      expect(mapped.x, closeTo(400.0, 1e-9));
      expect(mapped.y, closeTo(300.0, 1e-9));
      expect(centered.sceneCenter.x, closeTo(target.x, 1e-9));
      expect(centered.sceneCenter.y, closeTo(target.y, 1e-9));
    });

    test(
      'fitToScene handles empty scene, deleted-only scene, and large scene',
      () {
        const viewport = SceneViewport(width: 800, height: 600, zoom: 2);

        // Empty scene resets zoom to 1 and centers on (0, 0).
        final emptyFit = viewport.fitToScene(Scene());
        expect(emptyFit.zoom, 1.0);
        expect(emptyFit.sceneCenter.x, closeTo(0.0, 1e-9));
        expect(emptyFit.sceneCenter.y, closeTo(0.0, 1e-9));

        // Scene with only deleted elements behaves as empty.
        final deletedOnly = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'del',
              x: 1000,
              y: 1000,
              width: 500,
              height: 500,
              isDeleted: true,
            ),
          ],
        );
        final deletedFit = viewport.fitToScene(deletedOnly);
        expect(deletedFit.zoom, 1.0);
        expect(deletedFit.sceneCenter.x, closeTo(0.0, 1e-9));
        expect(deletedFit.sceneCenter.y, closeTo(0.0, 1e-9));

        // Large scene scales down to fit within padding (24px each side => 752x552).
        final largeScene = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: -500,
              y: -400,
              width: 1000,
              height: 800,
            ),
            ExcalidrawRectangleElement(
              id: 'r2',
              x: 1500,
              y: 1000,
              width: 500,
              height: 600,
            ),
          ],
        );
        // Total bounds: [-500, -400, 2000, 1600] => 2500 x 2000, center (750, 600).
        // Available: 752 x 552 => min(752/2500=0.3008, 552/2000=0.276) = 0.276.
        final largeFit = viewport.fitToScene(largeScene);
        expect(largeFit.zoom, closeTo(552 / 2000, 1e-9));
        expect(largeFit.sceneCenter.x, closeTo(750, 1e-9));
        expect(largeFit.sceneCenter.y, closeTo(600, 1e-9));

        // Zero-size viewport returns unchanged.
        const zeroViewport = SceneViewport();
        expect(zeroViewport.fitToScene(largeScene), zeroViewport);
      },
    );

    test(
      'fitToBounds caps default maxZoom at 1 and handles zero-area bounds',
      () {
        const viewport = SceneViewport(width: 800, height: 600);

        // Small bounds don't zoom past 1.0 by default.
        final smallFit = viewport.fitToBounds(const Bounds(100, 100, 200, 150));
        expect(smallFit.zoom, 1.0);
        expect(smallFit.sceneCenter.x, closeTo(150, 1e-9));
        expect(smallFit.sceneCenter.y, closeTo(125, 1e-9));

        // Zero-area bounds center at zoom 1.0.
        final pointFit = viewport.fitToBounds(const Bounds(300, 200, 300, 200));
        expect(pointFit.zoom, 1.0);
        expect(pointFit.sceneCenter.x, closeTo(300, 1e-9));
        expect(pointFit.sceneCenter.y, closeTo(200, 1e-9));
      },
    );

    test(
      'fitToScene handles empty scene, deleted-only scene, and large scene',
      () {
        const viewport = SceneViewport(width: 800, height: 600, zoom: 2);

        // Empty scene resets zoom to 1 and centers on (0, 0).
        final emptyFit = viewport.fitToScene(Scene());
        expect(emptyFit.zoom, 1.0);
        expect(emptyFit.sceneCenter.x, closeTo(0.0, 1e-9));
        expect(emptyFit.sceneCenter.y, closeTo(0.0, 1e-9));

        // Scene with only deleted elements behaves as empty.
        final deletedOnly = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'del',
              x: 1000,
              y: 1000,
              width: 500,
              height: 500,
              isDeleted: true,
            ),
          ],
        );
        final deletedFit = viewport.fitToScene(deletedOnly);
        expect(deletedFit.zoom, 1.0);
        expect(deletedFit.sceneCenter.x, closeTo(0.0, 1e-9));
        expect(deletedFit.sceneCenter.y, closeTo(0.0, 1e-9));

        // Large scene scales down to fit within padding (24px each side => 752x552).
        final largeScene = Scene(
          elements: <ExcalidrawElement>[
            ExcalidrawRectangleElement(
              id: 'r1',
              x: -500,
              y: -400,
              width: 1000,
              height: 800,
            ),
            ExcalidrawRectangleElement(
              id: 'r2',
              x: 1500,
              y: 1000,
              width: 500,
              height: 600,
            ),
          ],
        );
        // Total bounds: [-500, -400, 2000, 1600] => 2500 x 2000, center (750, 600).
        // Available: 752 x 552 => min(752/2500=0.3008, 552/2000=0.276) = 0.276.
        final largeFit = viewport.fitToScene(largeScene);
        expect(largeFit.zoom, closeTo(552 / 2000, 1e-9));
        expect(largeFit.sceneCenter.x, closeTo(750, 1e-9));
        expect(largeFit.sceneCenter.y, closeTo(600, 1e-9));

        // Zero-size viewport returns unchanged.
        const zeroViewport = SceneViewport();
        expect(zeroViewport.fitToScene(largeScene), zeroViewport);
      },
    );

    test(
      'fitToBounds caps default maxZoom at 1 and handles zero-area bounds',
      () {
        const viewport = SceneViewport(width: 800, height: 600);

        // Small bounds don't zoom past 1.0 by default.
        final smallFit = viewport.fitToBounds(const Bounds(100, 100, 200, 150));
        expect(smallFit.zoom, 1.0);
        expect(smallFit.sceneCenter.x, closeTo(150, 1e-9));
        expect(smallFit.sceneCenter.y, closeTo(125, 1e-9));

        // Zero-area bounds center at zoom 1.0.
        final pointFit = viewport.fitToBounds(const Bounds(300, 200, 300, 200));
        expect(pointFit.zoom, 1.0);
        expect(pointFit.sceneCenter.x, closeTo(300, 1e-9));
        expect(pointFit.sceneCenter.y, closeTo(200, 1e-9));
      },
    );

    test('equality, hashCode, and toString', () {
      const a = SceneViewport(
        scrollX: 1,
        scrollY: 2,
        zoom: 1.5,
        width: 100,
        height: 80,
      );
      const b = SceneViewport(
        scrollX: 1,
        scrollY: 2,
        zoom: 1.5,
        width: 100,
        height: 80,
      );
      final c = a.copyWith(zoom: 2);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('SceneViewport('));
    });
  });
}
