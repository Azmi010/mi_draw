import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  group('CollaboratorOverlayPainter (T4.09)', () {
    test('parses hex colors and selects readable foreground contrast', () {
      expect(parseCollaboratorColor('#e03131'), const Color(0xFFE03131));
      expect(parseCollaboratorColor('#f0a'), const Color(0xFFFF00AA));
      expect(parseCollaboratorColor('#801971c2'), const Color(0x801971C2));
      expect(parseCollaboratorColor('not-a-hex'), const Color(0xFF1971C2));

      expect(
        collaboratorLabelForeground(const Color(0xFF1E1E1E)),
        const Color(0xFFFFFFFF),
      );
      expect(
        collaboratorLabelForeground(const Color(0xFFFFEE00)),
        const Color(0xFF1E1E1E),
      );
    });

    test('paints cursor, name badge, and laser trail without throwing', () {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      CollaboratorOverlayPainter(
        viewport: const SceneViewport(),
        collaborators: <MiDrawCollaborator>[
          MiDrawCollaborator(
            id: 'u1',
            name: 'Alice',
            color: '#e03131',
            pointer: const Point2D(80, 90),
            isButtonDown: true,
          ),
          MiDrawCollaborator(
            id: 'u2',
            name: 'Bob',
            color: '#2f9e44',
            pointer: const Point2D(200, 150),
            isLaserActive: true,
            laserTrail: const <Point2D>[
              Point2D(120, 110),
              Point2D(160, 130),
              Point2D(200, 150),
            ],
          ),
          MiDrawCollaborator(id: 'hidden', name: 'Ghost', color: '#1971c2'),
        ],
      ).paint(canvas, const Size(400, 300));
      recorder.endRecording().dispose();
    });

    test('shouldRepaint detects viewport and collaborator list changes', () {
      final c1 = MiDrawCollaborator(
        id: 'u1',
        name: 'Alice',
        color: '#e03131',
        pointer: const Point2D(10, 20),
      );
      final c1Moved = c1.copyWith(pointer: const Point2D(30, 40));

      final p1 = CollaboratorOverlayPainter(
        viewport: const SceneViewport(),
        collaborators: <MiDrawCollaborator>[c1],
      );
      final pSame = CollaboratorOverlayPainter(
        viewport: const SceneViewport(),
        collaborators: <MiDrawCollaborator>[c1.copyWith()],
      );
      final pMoved = CollaboratorOverlayPainter(
        viewport: const SceneViewport(),
        collaborators: <MiDrawCollaborator>[c1Moved],
      );
      final pZoomed = CollaboratorOverlayPainter(
        viewport: const SceneViewport(zoom: 1.5),
        collaborators: <MiDrawCollaborator>[c1],
      );

      expect(p1.shouldRepaint(pSame), isFalse);
      expect(p1.shouldRepaint(pMoved), isTrue);
      expect(p1.shouldRepaint(pZoomed), isTrue);
    });

    testWidgets('MiDrawCanvas mounts collaborator overlay without blocking '
        'pointer input', (tester) async {
      final controller = MiDrawController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiDrawCanvas(
              controller: controller,
              collaborators: <MiDrawCollaborator>[
                MiDrawCollaborator(
                  id: 'peer-1',
                  name: 'Sari',
                  color: '#1971c2',
                  pointer: const Point2D(120, 140),
                ),
                MiDrawCollaborator(
                  id: 'peer-2',
                  name: 'Budi',
                  color: '#e03131',
                  pointer: const Point2D(220, 180),
                  isLaserActive: true,
                  laserTrail: const <Point2D>[
                    Point2D(180, 160),
                    Point2D(220, 180),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      final customPaints = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(MiDrawCanvas),
          matching: find.byType(CustomPaint),
        ),
      );
      final overlayPainters = customPaints
          .map((w) => w.painter)
          .whereType<CollaboratorOverlayPainter>()
          .toList();

      expect(overlayPainters, hasLength(1));
      expect(overlayPainters.single.collaborators, hasLength(2));
      expect(overlayPainters.single.collaborators[0].name, 'Sari');
      expect(overlayPainters.single.collaborators[1].isLaserActive, isTrue);

      // Removing collaborators unmounts the overlay layer cleanly.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: MiDrawCanvas(controller: controller)),
        ),
      );
      await tester.pump();

      final afterRemove = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(MiDrawCanvas),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<CollaboratorOverlayPainter>()
          .toList();
      expect(afterRemove, isEmpty);
    });
  });
}
