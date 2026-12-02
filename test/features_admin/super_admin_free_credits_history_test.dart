// Super-admin : historique des compétitions gratuites d'un joueur.

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_history.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_free_credits_history_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:fluent_ui/fluent_ui.dart' show FluentApp, TextBox;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _moves = [
  FreeRewardCreditMove(
    id: 'm1',
    kind: 'paid_earn',
    delta: 2,
    balanceAfter: 7,
    createdAt: DateTime(2026, 12, 2, 9),
    competitionName: 'COUPE ARENA',
  ),
];

List<Override> _overrides({List<FreeRewardCreditMove>? moves}) => [
      playerFreeRewardCreditsProvider.overrideWith((ref, id) async => 7),
      playerFreeRewardCreditMovesProvider
          .overrideWith((ref, id) async => moves ?? _moves),
    ];

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  testWidgets('admin mobile : solde et mouvements du joueur', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: const MaterialApp(
          locale: Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SuperAdminFreeCreditsHistory(userId: 'p-1', username: 'kofi'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HISTORIQUE · KOFI'), findsWidgets);
    expect(find.text('Solde actuel : 7'), findsOneWidget);
    expect(find.text('Inscription payante validée'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('+ AJOUTER DES CRÉDITS'), findsOneWidget);
  });

  testWidgets('admin mobile : aucun mouvement', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(moves: const []),
        child: const MaterialApp(
          locale: Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SuperAdminFreeCreditsHistory(userId: 'p-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aucun mouvement.'), findsOneWidget);
  });

  testWidgets('console Windows : même historique', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: const FluentApp(
          locale: Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DesktopFreeCreditsHistoryPage(userId: 'p-1', username: 'kofi'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Solde actuel : 7'), findsOneWidget);
    expect(find.textContaining('COUPE ARENA'), findsOneWidget);

    // Ajout : la saisie refuse un nombre invalide, puis se ferme.
    await tester.tap(find.text('Ajouter des crédits'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextBox), '0');
    await tester.tap(find.text('Ajouter'));
    await tester.pump();
    expect(find.text('Entre un nombre entre 1 et 1000.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('Entre un nombre entre 1 et 1000.'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('console Windows : solde sur la fiche joueur', (tester) async {
    Widget badge(int? v) => ProviderScope(
          key: UniqueKey(),
          overrides: [
            playerFreeRewardCreditsProvider.overrideWith((ref, id) async => v),
          ],
          child: const FluentApp(home: DeskFreeCreditsBadge(playerId: 'p-1')),
        );
    await tester.pumpWidget(badge(4));
    await tester.pump();
    expect(find.text('🎁 Gratuites : 4'), findsOneWidget);

    await tester.pumpWidget(badge(null));
    await tester.pump();
    expect(find.textContaining('Gratuites'), findsNothing);
  });
}
