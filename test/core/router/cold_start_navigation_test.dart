import 'package:arena/core/router/cold_start_navigation.dart';
import 'package:arena/core/router/user_router.dart';
import 'package:arena/features/splash/splash_router.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

GoRouter _router() => GoRouter(
      initialLocation: UserRoutes.intro,
      routes: [
        GoRoute(
          path: UserRoutes.intro,
          builder: (_, __) => const SplashPage(nextRoute: UserRoutes.home),
        ),
        GoRoute(
          path: UserRoutes.home,
          builder: (_, __) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(
          path: '/profile',
          builder: (_, __) => const Scaffold(body: Text('PROFILE')),
        ),
        GoRoute(
          path: UserRoutes.matchAlarm,
          builder: (_, s) =>
              Scaffold(body: Text('ALARM ${s.pathParameters['id']}')),
        ),
      ],
    );

Future<void> _pump(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [firstLaunchProvider.overrideWith((ref) async => false)],
      child: MaterialApp.router(
        routerConfig: router,
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets("l'alarme ouverte pendant le splash survit à sa fin",
      (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);
    expect(find.byType(SplashPage), findsOneWidget);

    pushAboveHome(router, UserRoutes.matchAlarmPath('m1'));
    await tester.pump();
    // Au-delà de la fin du splash joueur (7 s).
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();

    expect(find.text('ALARM m1'), findsOneWidget);

    // Le retour ramène à l'accueil, pas au splash.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(find.byType(SplashPage), findsNothing);
  });

  testWidgets("hors splash, la pile de l'utilisateur est conservée",
      (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);
    router.go('/profile');
    await tester.pumpAndSettle(const Duration(seconds: 3));

    pushAboveHome(router, UserRoutes.matchAlarmPath('m1'));
    await tester.pumpAndSettle();
    expect(find.text('ALARM m1'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('PROFILE'), findsOneWidget);
  });
}
