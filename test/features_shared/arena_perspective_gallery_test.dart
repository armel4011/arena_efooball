// Galerie en perspective : glisser, flèches, voisines, mise à jour de liste.
import 'package:arena/features_shared/widgets/arena_perspective_gallery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final taps = <String>[];
  Widget app(List<String> ids, {bool reduced = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: ArenaPerspectiveGallery(
              ids: ids,
              itemBuilder: (_, i) => ElevatedButton(
                onPressed: () => taps.add(ids[i]),
                child: SizedBox(height: 200, child: Text(ids[i])),
              ),
            ),
          ),
        ),
      );
  const ids = ['a', 'b', 'c', 'd'];
  setUp(taps.clear);

  testWidgets('glisser amène la carte suivante, puis tout s’arrête',
      (t) async {
    await t.pumpWidget(app(ids));
    await t.drag(find.text('a'), const Offset(-250, 0));
    await t.pumpAndSettle();
    expect(find.text('2 / 4'), findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('une voisine touchée vient au centre sans déclencher son action',
      (t) async {
    await t.pumpWidget(app(ids));
    await t.tapAt(t.getCenter(find.text('b')));
    await t.pumpAndSettle();
    expect(taps, isEmpty);
    expect(find.text('2 / 4'), findsOneWidget);
    await t.tap(find.text('b'));
    expect(taps, ['b']);
  });

  testWidgets('les flèches s’arrêtent aux deux bouts', (t) async {
    await t.pumpWidget(app(ids, reduced: true));
    for (var i = 0; i < 6; i++) {
      await t.tap(find.byIcon(Icons.chevron_right));
      await t.pump();
    }
    expect(find.text('4 / 4'), findsOneWidget);
    await t.drag(find.text('d'), const Offset(-400, 0));
    await t.pumpAndSettle();
    expect(find.text('4 / 4'), findsOneWidget);
  });

  testWidgets('la carte choisie le reste quand la liste change', (t) async {
    await t.pumpWidget(app(ids));
    await t.tap(find.byIcon(Icons.chevron_right));
    await t.pumpAndSettle();
    await t.pumpWidget(app(const ['x', 'a', 'b']));
    await t.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    await t.pumpWidget(app(const ['x']));
    await t.pumpAndSettle();
    await t.tap(find.text('x'));
    expect(taps, ['x']);
  });
}
