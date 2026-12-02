// Écran super-admin : réglage du plafond des compétitions gratuites.

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_settings.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeFreeCreditsRepo implements FreeRewardCreditsRepository {
  FakeFreeCreditsRepo(this.settings);

  FreeRewardCreditSettings settings;
  final saved = <(int, int)>[];

  @override
  Future<FreeRewardCreditSettings> fetchSettings() async => settings;

  @override
  Future<void> saveSettings({required int initial, required int cap}) async =>
      saved.add((initial, cap));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrap(FakeFreeCreditsRepo repo) => ProviderScope(
      overrides: [freeRewardCreditsRepositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: SuperAdminFreeCreditsSettings()),
    );

void main() {
  testWidgets('charge le plafond, le modifie et enregistre', (tester) async {
    final repo = FakeFreeCreditsRepo(
      const FreeRewardCreditSettings(initial: 5, cap: 20),
    );
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text('20'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    await tester.tap(find.byTooltip('Plafond +1'));
    await tester.pump();
    expect(find.text('21'), findsOneWidget);

    await tester.tap(find.widgetWithText(ArenaButton, 'ENREGISTRER'));
    await tester.pumpAndSettle();
    expect(repo.saved, [(5, 21)]);
    expect(find.text('Réglages enregistrés.'), findsOneWidget);
  });

  testWidgets('« Sans plafond » enregistre 0, et se désactive en restaurant',
      (tester) async {
    final repo = FakeFreeCreditsRepo(
      const FreeRewardCreditSettings(initial: 5, cap: 12),
    );
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.byTooltip('Plafond +1'), findsNothing);
    await tester.tap(find.widgetWithText(ArenaButton, 'ENREGISTRER'));
    await tester.pumpAndSettle();
    expect(repo.saved.last, (5, 0));

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('12'), findsOneWidget);
  });
}
