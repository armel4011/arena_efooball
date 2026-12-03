// Écran de démarrage ULTRA+ (app joueur) : 7 s, toucher pour passer.

import 'package:arena/features/splash/ultra_splash_screen.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(VoidCallback onComplete, {bool reduced = false}) => MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: UltraSplashScreen(onComplete: onComplete),
        ),
      ),
    );

/// Écran de téléphone (1080 × 2340, ×3), remis à zéro après le test.
void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1080, 2340)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('déroule la séquence puis se termine après 7 s', (tester) async {
    _phone(tester);
    var done = 0;
    await tester.pumpWidget(_wrap(() => done++));

    await tester.pump(const Duration(milliseconds: 2700));
    expect(find.text('ARENA'), findsOneWidget);
    expect(find.text('E-SPORT PANAFRICAIN'), findsOneWidget);

    await tester.pump(
        const Duration(milliseconds: 700)); // 3,4 s réelles ≈ 4,9 au scénario
    expect(find.text('EFOOTBALL'), findsOneWidget);

    await tester
        .pump(const Duration(milliseconds: 2700)); // 6,1 s ≈ 8,7 au scénario
    expect(find.text('JOUE. GAGNE. ENCAISSE.'), findsOneWidget);
    expect(done, 0);

    await tester.pump(const Duration(milliseconds: 1000)); // 7,1 s
    expect(done, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(done, 1, reason: 'une seule fin');
  });

  testWidgets('un toucher passe immédiatement à la suite', (tester) async {
    _phone(tester);
    var done = 0;
    await tester.pumpWidget(_wrap(() => done++));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text("Touche l'écran pour passer"), findsOneWidget);

    await tester.tap(find.byType(UltraSplashScreen));
    expect(done, 1);
    await tester.pump(const Duration(seconds: 8));
    expect(done, 1, reason: 'la minuterie ne relance pas la fin');
  });

  testWidgets('animations réduites : image fixe, fin après 2 s',
      (tester) async {
    _phone(tester);
    var done = 0;
    await tester.pumpWidget(_wrap(() => done++, reduced: true));
    await tester.pump();
    expect(find.text('JOUE. GAGNE. ENCAISSE.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(done, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, 1);
  });
}
