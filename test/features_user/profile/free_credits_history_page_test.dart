// Historique des mouvements de compétitions gratuites avec récompense.

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_shared/widgets/free_credit_move_tile.dart';
import 'package:arena/features_user/profile/free_credits_history_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

FreeRewardCreditMove _move(
  String kind,
  int delta,
  int after, {
  String? comp,
  String? who,
}) =>
    FreeRewardCreditMove(
      id: '$kind$delta',
      kind: kind,
      delta: delta,
      balanceAfter: after,
      createdAt: DateTime(2026, 12, 2, 10),
      competitionName: comp,
      relatedUsername: who,
    );

Widget _wrap(List<FreeRewardCreditMove> moves, {int? balance = 4}) =>
    ProviderScope(
      overrides: [
        myFreeRewardCreditsProvider.overrideWith((ref) async => balance),
        myFreeRewardCreditMovesProvider.overrideWith((ref) async => moves),
      ],
      child: const MaterialApp(
        locale: Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: FreeCreditsHistoryPage(),
      ),
    );

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  testWidgets('liste les mouvements avec libellé, signe et solde',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap([
        _move('transfer_in', 2, 4, who: 'kofi'),
        _move('free_consume', -1, 2, comp: 'COUPE ARENA'),
        _move('initial_grant', 5, 5),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('4 restantes'), findsOneWidget);
    expect(find.text('Reçu de kofi'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('Inscription à une compétition gratuite'), findsOneWidget);
    expect(find.textContaining('COUPE ARENA'), findsOneWidget);
    expect(find.text('-1'), findsOneWidget);
    expect(find.text('Solde de départ'), findsOneWidget);
  });

  testWidgets('historique vide : message', (tester) async {
    await tester.pumpWidget(_wrap(const []));
    await tester.pumpAndSettle();
    expect(find.text("Aucun mouvement pour l'instant."), findsOneWidget);
  });

  testWidgets('libellés de tous les types', (tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            l10n = AppLocalizations.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    String label(String kind, {String? who}) =>
        freeCreditMoveLabel(l10n, _move(kind, 1, 1, who: who));

    expect(label('free_refund'), contains('rendu'));
    expect(label('paid_earn'), 'Inscription payante validée');
    expect(label('paid_reverse'), 'Paiement remboursé');
    expect(label('admin_adjust'), contains('ARENA'));
    expect(label('referral_reward', who: 'ama'), 'Parrainage : ama a joué');
    expect(label('transfer_out'), 'Offert à un joueur');
  });
}
