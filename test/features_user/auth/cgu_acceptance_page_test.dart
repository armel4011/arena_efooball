import 'package:arena/core/legal/legal_docs.dart';
import 'package:arena/core/router/user_router.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/auth/cgu_acceptance_page.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

GoRouter _router(Widget body) => GoRouter(
      initialLocation: UserRoutes.cguAcceptance,
      routes: [
        GoRoute(
          path: UserRoutes.cguAcceptance,
          builder: (_, __) => body,
        ),
        GoRoute(
          path: UserRoutes.home,
          builder: (_, __) =>
              const Scaffold(body: Center(child: Text('HOME_STUB'))),
        ),
      ],
    );

Widget _scoped() => ProviderScope(
      child: MaterialApp.router(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: _router(const CguAcceptancePage()),
      ),
    );

void main() {
  testWidgets('renders title, country picker, WhatsApp field and two consents',
      (tester) async {
    await tester.pumpWidget(_scoped());
    await tester.pumpAndSettle();

    expect(find.textContaining('COMPLÈTE TON'), findsOneWidget);
    expect(find.text('PAYS'), findsOneWidget);
    expect(find.textContaining('WHATSAPP'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(2));
  });

  testWidgets(
    'CTA stays disabled until CGU, a valid WhatsApp AND an adult birth date',
    (tester) async {
      await tester.pumpWidget(_scoped());
      await tester.pumpAndSettle();

      // Disabled at start.
      var btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
      expect(btn.onPressed, isNull);

      // Tick CGU only — still disabled (no WhatsApp).
      // La page contient maintenant pays + WhatsApp + 2 doc links avant
      // les checkboxes — ensureVisible() pour que le tap atterrisse.
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
      expect(btn.onPressed, isNull);

      // Valid WhatsApp but no birth date yet — still disabled (18+ check,
      // same as the e-mail sign-up).
      await tester.enterText(find.byType(TextField).first, '0707070707');
      await tester.pump();
      btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
      expect(btn.onPressed, isNull);

      // Pick the default date offered by the picker (20 years ago) — enables.
      await tester.ensureVisible(find.text('Choisir ta date de naissance'));
      await tester.tap(find.text('Choisir ta date de naissance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
      expect(btn.onPressed, isNotNull);
    },
  );

  testWidgets('marketing checkbox can be toggled independently',
      (tester) async {
    await tester.pumpWidget(_scoped());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byType(Checkbox).last);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pump();

    // CTA still disabled (no CGU + no WhatsApp).
    final btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
    expect(btn.onPressed, isNull);

    final marketingCheckbox =
        tester.widget<Checkbox>(find.byType(Checkbox).last);
    expect(marketingCheckbox.value, isTrue);
  });

  testWidgets(
    'nouvelle version des CGU : seulement les liens et la case, profil gardé',
    (tester) async {
      final profile = Profile(
        id: 'u1',
        username: 'joueur',
        email: 'u1@arena.test',
        countryCode: 'CM',
        whatsappNumber: '+237690000000',
        birthDate: DateTime.utc(2000),
        cguAcceptedAt: DateTime.utc(2026),
        cguVersionAccepted: '2026-05-01',
      );
      expect(profile.needsCguAcceptance, isTrue);
      expect(
        profile.copyWith(cguVersionAccepted: kCguVersion).needsCguAcceptance,
        isFalse,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentProfileProvider.overrideWith((ref) => Stream.value(profile)),
          ],
          child: MaterialApp.router(
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: _router(const CguAcceptancePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('ont changé'), findsOneWidget);
      expect(find.textContaining('WHATSAPP'), findsNothing);
      expect(find.text('Choisir ta date de naissance'), findsNothing);
      // Une seule case : l'accord marketing déjà donné ne change pas.
      expect(find.byType(Checkbox), findsOneWidget);

      var btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
      expect(btn.onPressed, isNull);
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      btn = tester.widget<ArenaButton>(find.byType(ArenaButton));
      expect(btn.onPressed, isNotNull);
    },
  );
}
