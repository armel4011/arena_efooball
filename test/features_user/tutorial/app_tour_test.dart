// Tests — visite guidée (AppTourOverlay) et règle d'éligibilité.

import 'package:arena/data/models/profile.dart';
import 'package:arena/features_user/tutorial/app_tour_controller.dart';
import 'package:arena/features_user/tutorial/app_tour_overlay.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  group('isAppTourEligible', () {
    final now = DateTime(2026, 12, 7);

    test('compte récent → proposé', () {
      final p = Profile(
        id: 'u1',
        username: 'a',
        countryCode: 'CM',
        createdAt: now.subtract(const Duration(days: 3)),
      );
      expect(isAppTourEligible(p, now: now), isTrue);
    });

    test('compte ancien → non proposé', () {
      final p = Profile(
        id: 'u1',
        username: 'a',
        countryCode: 'CM',
        createdAt: now.subtract(const Duration(days: 90)),
      );
      expect(isAppTourEligible(p, now: now), isFalse);
    });

    test('date de création inconnue → proposé', () {
      const p = Profile(id: 'u1', username: 'a', countryCode: 'CM');
      expect(isAppTourEligible(p, now: now), isTrue);
    });
  });

  group('AppTourOverlay', () {
    Future<void> pumpHost(
      WidgetTester tester, {
      required List<int> shownTabs,
      required List<AppTourResult> results,
    }) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    results.add(
                      await showAppTour(
                        context,
                        onShowTab: shownTabs.add,
                        targetRect: (tab) =>
                            Rect.fromLTWH(20.0 + tab * 95, 820, 90, 56),
                      ),
                    );
                  },
                  child: const Text('start'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('start'));
      await tester.pumpAndSettle();
    }

    testWidgets('parcourt les 4 onglets puis la carte de fin', (tester) async {
      final tabs = <int>[];
      final results = <AppTourResult>[];
      await pumpHost(tester, shownTabs: tabs, results: results);

      expect(find.text('Ton accueil'), findsOneWidget);
      expect(find.text('1/5'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Suivant'));
        await tester.pumpAndSettle();
      }
      expect(tabs, [0, 1, 2, 3]);
      expect(find.text('Prêt à jouer !'), findsOneWidget);
      expect(find.text("Voir le déroulé d'un match"), findsOneWidget);

      await tester.tap(find.text("C'est parti"));
      await tester.pumpAndSettle();
      expect(results, [AppTourResult.done]);
      expect(find.byType(AppTourOverlay), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('« Passer » ferme la visite', (tester) async {
      final results = <AppTourResult>[];
      await pumpHost(tester, shownTabs: [], results: results);
      await tester.tap(find.text('Passer'));
      await tester.pumpAndSettle();
      expect(results, [AppTourResult.skipped]);
    });

    testWidgets('la fin peut ouvrir le guide', (tester) async {
      final results = <AppTourResult>[];
      await pumpHost(tester, shownTabs: [], results: results);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Suivant'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text("Voir le déroulé d'un match"));
      await tester.pumpAndSettle();
      expect(results, [AppTourResult.openGuide]);
    });
  });
}
