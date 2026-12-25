import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_draw/mi_draw.dart';

void main() {
  testWidgets('two local MiDrawCanvas instances mirror changes via JSON deltas '
      'without a server (T4.11)', (tester) async {
    late MiDrawController clientA;
    late MiDrawController clientB;
    var echoesToA = 0;
    var echoesToB = 0;

    clientA = MiDrawController(
      onChange: (change) {
        echoesToB += 1;
        clientB.applyRemoteChange(MiDrawChange.fromJson(change.toJson()));
      },
    );
    clientB = MiDrawController(
      onChange: (change) {
        echoesToA += 1;
        clientA.applyRemoteChange(MiDrawChange.fromJson(change.toJson()));
      },
    );
    addTearDown(clientA.dispose);
    addTearDown(clientB.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: <Widget>[
              Expanded(child: MiDrawCanvas(controller: clientA)),
              Expanded(child: MiDrawCanvas(controller: clientB)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    // Add on A -> appears on B without echoing back to A.
    clientA.addElement(
      ExcalidrawRectangleElement(
        id: 'sync-rect',
        x: 30,
        y: 40,
        width: 100,
        height: 60,
        seed: 7,
        index: 'a0',
      ),
    );
    await tester.pump();

    expect(clientB.getElementById('sync-rect'), isNotNull);
    expect(echoesToB, 1);
    expect(echoesToA, 0);

    // Move on B -> updates on A without echoing back to B.
    clientB.moveElements(const <String>['sync-rect'], dx: 50, dy: 25);
    await tester.pump();

    expect(clientA.getElementById('sync-rect')?.x, 80);
    expect(clientA.getElementById('sync-rect')?.y, 65);
    expect(echoesToA, 1);
    expect(echoesToB, 1);

    // Undo on B -> reverts on both A and B.
    expect(clientB.undo(), isTrue);
    await tester.pump();
    expect(clientA.getElementById('sync-rect')?.x, 30);
    expect(clientB.getElementById('sync-rect')?.x, 30);

    // Delete on A -> soft-deleted on both A and B.
    clientA
      ..selectElement('sync-rect')
      ..deleteSelectedElements();
    await tester.pump();
    expect(clientA.getElementById('sync-rect'), isNull);
    expect(clientB.getElementById('sync-rect'), isNull);
  });
}
