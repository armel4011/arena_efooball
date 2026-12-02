// Tests UI — RegistrationConfirmPage (checkout d'inscription).
//
// ConsumerStatefulWidget piloté par ses paramètres de constructeur. Au build il
// lit `referralEligibilityProvider(id)` : sans session (currentSessionProvider
// retombe à null en test), l'éligibilité renvoie target=0 → pas de gating, et
// aucun accès Supabase. On vérifie donc le rendu sans override particulier.

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/competitions/registration_confirm_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _scoped({int entryFeeXaf = 1000, int? freeCredits}) => ProviderScope(
      overrides: [
        myFreeRewardCreditsProvider.overrideWith((ref) async => freeCredits),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RegistrationConfirmPage(
          competitionId: 'c-1',
          competitionName: 'COUPE ARENA',
          gameLabel: 'eFootball',
          gameEmoji: '⚽',
          dateLabel: '14/06 10:30',
          formatLabel: 'Élimination directe',
          entryFeeXaf: entryFeeXaf,
          totalPrizeXaf: 50000,
          prizeDistribution: const [50, 30, 20],
        ),
      ),
    );

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  Future<void> bumpViewport(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('rend le checkout avec le nom et la répartition des gains',
      (tester) async {
    await bumpViewport(tester);
    await tester.pumpWidget(_scoped());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('CHECKOUT'), findsOneWidget);
    expect(find.text('COUPE ARENA'), findsOneWidget);
    expect(find.text('RÉPARTITION DES GAINS'), findsOneWidget);
  });

  testWidgets('gratuite avec récompense sans crédit : bouton bloqué + message',
      (tester) async {
    await bumpViewport(tester);
    await tester.pumpWidget(_scoped(entryFeeXaf: 0, freeCredits: 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Aucune restante'), findsOneWidget);
    final cta = tester.widget<ArenaButton>(
      find.widgetWithText(ArenaButton, 'PLUS DE COMPÉTITION GRATUITE'),
    );
    expect(cta.onPressed, isNull);
  });

  testWidgets('gratuite avec récompense avec crédits : solde affiché',
      (tester) async {
    await bumpViewport(tester);
    await tester.pumpWidget(_scoped(entryFeeXaf: 0, freeCredits: 4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('4 restantes'), findsOneWidget);
    expect(find.text('PLUS DE COMPÉTITION GRATUITE'), findsNothing);
  });

  testWidgets('payante : annonce le gain de crédits', (tester) async {
    await bumpViewport(tester);
    await tester.pumpWidget(_scoped(entryFeeXaf: 1000));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('+2 compétitions gratuites'), findsOneWidget);
  });
}
