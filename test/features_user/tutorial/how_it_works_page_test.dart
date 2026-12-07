// Test UI — HowItWorksPage (« Comment ça marche »).

import 'package:arena/features_user/tutorial/how_it_works_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  for (final locale in const ['fr', 'en', 'es', 'pt', 'ar']) {
    testWidgets('affiche les 7 étapes et les règles ($locale)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 4000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const HowItWorksPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final n in ['1', '2', '3', '4', '5', '6', '7']) {
        expect(find.text(n), findsOneWidget);
      }
      final l10n = await AppLocalizations.delegate.load(Locale(locale));
      expect(find.text(l10n.guideStep1Title), findsOneWidget);
      expect(find.text(l10n.guideRulesTitle), findsOneWidget);
      expect(find.text(l10n.guideReplayTour), findsOneWidget);
    });
  }
}
