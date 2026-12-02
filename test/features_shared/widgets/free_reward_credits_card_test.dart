import 'package:arena/features_shared/widgets/free_reward_credits_card.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('solde positif : nombre restant + règle pour en regagner',
      (tester) async {
    await tester.pumpWidget(_wrap(const FreeRewardCreditsCard(balance: 3)));
    expect(find.text('Compétitions gratuites avec récompense'), findsOneWidget);
    expect(find.text('3 restantes'), findsOneWidget);
    expect(find.textContaining('+1 par tranche de 500 F CFA'), findsOneWidget);
  });

  testWidgets("écran d'inscription : rappelle la consommation",
      (tester) async {
    await tester.pumpWidget(
      _wrap(const FreeRewardCreditsCard(balance: 1, consumeHint: true)),
    );
    expect(find.text('1 restante'), findsOneWidget);
    expect(find.textContaining('utilise 1 de tes'), findsOneWidget);
  });

  testWidgets('solde à 0 (ou négatif) : message explicite', (tester) async {
    await tester.pumpWidget(
      _wrap(const FreeRewardCreditsCard(balance: -2, consumeHint: true)),
    );
    expect(find.text('Aucune restante'), findsOneWidget);
    expect(
      find.textContaining("Tu n'as plus de compétition gratuite"),
      findsOneWidget,
    );
  });

  testWidgets('bouton « Offrir à un ami » si solde > 0', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(FreeRewardCreditsCard(balance: 2, onGift: () => tapped = true)),
    );
    await tester.tap(find.text('Offrir à un ami'));
    expect(tapped, isTrue);
  });

  testWidgets("pas de bouton d'offre à 0", (tester) async {
    await tester.pumpWidget(
      _wrap(FreeRewardCreditsCard(balance: 0, onGift: () {})),
    );
    expect(find.text('Offrir à un ami'), findsNothing);
  });

  testWidgets("lien « Voir l'historique »", (tester) async {
    var opened = false;
    await tester.pumpWidget(
      _wrap(FreeRewardCreditsCard(balance: 0, onHistory: () => opened = true)),
    );
    await tester.tap(find.text("Voir l'historique"));
    expect(opened, isTrue);
  });
}
