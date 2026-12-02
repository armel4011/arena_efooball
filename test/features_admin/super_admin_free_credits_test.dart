// Ligne « crédits gratuits » de la fiche joueur super-admin.

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(int? balance) => ProviderScope(
      overrides: [
        playerFreeRewardCreditsProvider
            .overrideWith((ref, id) async => balance),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SuperAdminFreeCreditsLine(playerId: 'p-1', username: 'joueur'),
        ),
      ),
    );

void main() {
  testWidgets('affiche le solde et le bouton de correction', (tester) async {
    await tester.pumpWidget(_wrap(3));
    await tester.pump();
    expect(find.text('🎁 Gratuites avec récompense : 3'), findsOneWidget);
    expect(find.byTooltip('Corriger le solde'), findsOneWidget);
    expect(find.byTooltip('Historique'), findsOneWidget);
  });

  testWidgets('ouvre la saisie de correction', (tester) async {
    await tester.pumpWidget(_wrap(0));
    await tester.pump();
    await tester.tap(find.byTooltip('Corriger le solde'));
    await tester.pumpAndSettle();
    expect(find.text('Corriger le solde'), findsWidgets);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Valider'), findsNothing);
  });

  testWidgets('solde inconnu : rien affiché', (tester) async {
    await tester.pumpWidget(_wrap(null));
    await tester.pump();
    expect(find.byType(IconButton), findsNothing);
  });
}
