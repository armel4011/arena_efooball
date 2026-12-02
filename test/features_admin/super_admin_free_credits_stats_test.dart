// Tableau de bord super-admin : carte « Compétitions gratuites ».

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_stats.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _stats = FreeRewardCreditStats.fromJson(const {
  'players': 40,
  'total_balance': 120,
  'players_with': 30,
  'players_at_zero': 10,
  'consumed_30d': 25,
  'earned_paid_30d': 12,
  'referral_30d': 3,
  'transferred_30d': 4,
  'admin_30d': -2,
});

Widget _wrap(FreeRewardCreditStats? s, {VoidCallback? onTap}) => ProviderScope(
      overrides: [
        freeRewardCreditStatsProvider.overrideWith(
          (ref) async => s ?? (throw Exception('non migré')),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body:
              SingleChildScrollView(child: FreeCreditsStatsCard(onTap: onTap)),
        ),
      ),
    );

void main() {
  test('lecture JSON + part des joueurs à 0', () {
    expect(_stats.totalBalance, 120);
    expect(_stats.zeroRatio, 0.25);
    expect(FreeRewardCreditStats.fromJson(const {}).zeroRatio, 0);
  });

  testWidgets('affiche le solde en circulation et les mouvements 30 j',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(_wrap(_stats, onTap: () => tapped = true));
    await tester.pumpAndSettle();
    expect(find.text('120 en circulation'), findsOneWidget);
    expect(find.text('30 / 40'), findsOneWidget);
    expect(find.text('10 (25 %)'), findsOneWidget);
    expect(find.text('+12'), findsOneWidget);
    expect(find.text('-2'), findsOneWidget);
    await tester.tap(find.text('120 en circulation'));
    expect(tapped, isTrue);
  });

  testWidgets('statistiques indisponibles : carte masquée', (tester) async {
    await tester.pumpWidget(_wrap(null));
    await tester.pumpAndSettle();
    expect(find.textContaining('COMPÉTITIONS GRATUITES'), findsNothing);
  });
}
