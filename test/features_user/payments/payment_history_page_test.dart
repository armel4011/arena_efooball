// Tests UI — PaymentHistoryPage (P6, 2 onglets PAIEMENTS / GAINS).
//
// ConsumerWidget : flux `myPaymentsProvider` + `myPayoutsProvider`. On override
// les deux avec des listes vides et on vérifie le rendu des onglets et de leurs
// états vides respectifs.

import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:arena/data/repositories/payment_repository.dart';
import 'package:arena/data/repositories/payout_repository.dart';
import 'package:arena/features_user/payments/payment_history_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _scoped({List<GiftClaim> gifts = const []}) => ProviderScope(
      overrides: [
        myGiftClaimsProvider.overrideWith((ref) async => gifts),
        myPaymentsProvider.overrideWith(
          (ref) => Stream<List<PaymentRecord>>.value(const []),
        ),
        myPayoutsProvider.overrideWith((ref) async => <PayoutRecord>[]),
      ],
      child: const MaterialApp(
        locale: Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PaymentHistoryPage(),
      ),
    );

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  Future<void> bumpViewport(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('onglet PAIEMENTS vide → message vide', (tester) async {
    await bumpViewport(tester);
    await tester.pumpWidget(_scoped());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('HISTORIQUE'), findsOneWidget);
    expect(find.text('PAIEMENTS'), findsOneWidget);
    expect(find.text('GAINS'), findsOneWidget);
    expect(find.text('Aucun paiement pour le moment.'), findsOneWidget);
  });

  testWidgets('onglet GAINS vide → message vide', (tester) async {
    await bumpViewport(tester);
    await tester.pumpWidget(_scoped());
    await tester.pumpAndSettle();

    await tester.tap(find.text('GAINS'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Aucun gain pour le moment'),
      findsOneWidget,
    );
  });

  testWidgets('onglet GAINS : un lot à réclamer propose livraison et argent',
      (tester) async {
    await bumpViewport(tester);
    final claim = GiftClaim.fromJson({
      'id': 'g1',
      'competition_id': 'c1',
      'user_id': 'u1',
      'rank': 1,
      'gift': {'rank': 1, 'title': 'Console de jeu', 'cash_alternative': 150000},
      'currency': 'XAF',
      'country_code': 'CM',
      'status': 'awaiting_winner',
      'deadline_at':
          DateTime.now().add(const Duration(days: 10)).toUtc().toIso8601String(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'competitions': {'name': 'Coupe test'},
    });
    await tester.pumpWidget(_scoped(gifts: [claim]));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('GAINS'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(tester.takeException(), isNull);
    expect(find.text('LOTS GAGNÉS'), findsOneWidget);
    expect(find.text('Console de jeu'), findsOneWidget);
    expect(find.text('Me le faire livrer'), findsOneWidget);
    expect(find.textContaining('Prendre 150'), findsOneWidget);
    expect(find.textContaining('Aucun gain'), findsNothing);
  });
}
