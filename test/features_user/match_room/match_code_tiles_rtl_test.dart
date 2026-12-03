// Le code de salle garde l'ordre de ses caractères en arabe (droite-à-gauche).
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dir in TextDirection.values) {
    testWidgets('ordre gauche-à-droite ($dir)', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: dir,
            child: const Scaffold(
              body: Center(
                child: MatchCodeTiles(code: 'AB12', color: Colors.blue),
              ),
            ),
          ),
        ),
      );
      final xs = [
        for (final c in ['A', 'B', '1', '2']) t.getCenter(find.text(c)).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
    });
  }
}
