// Chaque page doit être peinte sur un fond : le thème rend les Scaffold
// transparents, donc une route sans décor laisserait voir la précédente.
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra_routes.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('une route inconnue ou sans nom reçoit un décor', () {
    expect(arenaStageFor(null, admin: false), isNotNull);
    expect(arenaStageFor('inconnue', admin: true), isNotNull);
  });

  test('les pages à fond propre n’en reçoivent pas', () {
    expect(arenaStageFor('user.home', admin: false), isNull);
    expect(arenaStageFor('user.watchStream', admin: false), isNull);
  });

  test('la console admin reste rouge, sauf l’argent en or', () {
    expect(
      arenaStageFor('admin.matches', admin: true)!.$2,
      ArenaColors.neonRed,
    );
    expect(
      arenaStageFor('admin.superPayouts', admin: true)!.$2,
      ArenaColors.tierGoldWarm,
    );
  });

  testWidgets('toutes les plateformes passent par le décor', (_) async {
    for (final t in [arenaUserTheme, arenaAdminTheme]) {
      final builders = t.pageTransitionsTheme.builders;
      for (final p in TargetPlatform.values) {
        if (p == TargetPlatform.fuchsia) continue;
        expect(builders[p], isA<ArenaStagePageTransitionsBuilder>());
      }
    }
  });

  testWidgets('une page poussée sans nom est peinte sur le décor',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: arenaUserTheme, home: const Scaffold()),
    );
    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('appel')),
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.ancestor(of: find.text('appel'), matching: find.byType(ArenaStage)),
      findsOneWidget,
    );
  });
}
