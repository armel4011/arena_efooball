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

  test('saisie : ajout > 0 seulement, correction signée non nulle', () {
    expect(parseFreeCreditsInput('3', addOnly: true), 3);
    expect(parseFreeCreditsInput(' +4 ', addOnly: true), 4);
    expect(parseFreeCreditsInput('-2', addOnly: true), isNull);
    expect(parseFreeCreditsInput('0', addOnly: true), isNull);
    expect(parseFreeCreditsInput('abc', addOnly: true), isNull);
    expect(parseFreeCreditsInput('1001', addOnly: true), isNull);
    expect(parseFreeCreditsInput('-2', addOnly: false), -2);
    expect(parseFreeCreditsInput('0', addOnly: false), isNull);
  });

  testWidgets("bouton « + AJOUTER DES CRÉDITS » ouvre la saisie d'ajout",
      (tester) async {
    await tester.pumpWidget(_wrap(0));
    await tester.pump();
    await tester.tap(find.text('+ AJOUTER DES CRÉDITS'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter des crédits'), findsOneWidget);
    expect(
      find.text('Nombre de compétitions gratuites à ajouter'),
      findsOneWidget,
    );
  });

  testWidgets("saisie d'ajout : refuse un retrait, renvoie un ajout",
      (tester) async {
    int? result = -99;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<int>(
              context: context,
              builder: (_) => const FreeCreditsAdjustDialog(addOnly: true),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '-2');
    await tester.tap(find.text('Ajouter'));
    await tester.pump();
    expect(find.text('Entre un nombre entre 1 et 1000.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '3');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(result, 3);
  });
}
