// Le forfait (victoire donnée à l'adversaire) n'est jamais déclaré en un appui.
import 'package:arena/features_user/match_room/widgets/match_recording_actions_sheet.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<bool?> _ask(WidgetTester t, String tapText) async {
  bool? result;
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await confirmForfeit(context),
          child: const Text('go'),
        ),
      ),
    ),
  );
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
  expect(find.text('Déclarer forfait ?'), findsOneWidget);
  await t.tap(find.text(tapText));
  await t.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('annuler : pas de forfait', (t) async {
    expect(await _ask(t, 'Continuer le match'), isFalse);
  });

  testWidgets('confirmer : forfait', (t) async {
    expect(await _ask(t, 'Déclarer forfait'), isTrue);
  });
}
