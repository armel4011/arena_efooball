// Console Windows : depuis l'écran 2FA, « Changer de compte » ferme la
// session avant d'ouvrir la connexion (sinon le routeur y ramène).
import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/features_admin_desktop/auth/desktop_totp_verify_screen.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('« Changer de compte » déconnecte puis ouvre la connexion',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var signedOut = 0;
    final router = GoRouter(
      initialLocation: AdminDesktopRoutes.totpVerify,
      routes: [
        GoRoute(
          path: AdminDesktopRoutes.totpVerify,
          builder: (_, __) => const DesktopTotpVerifyScreen(),
        ),
        GoRoute(
          path: AdminDesktopRoutes.login,
          builder: (_, __) => const ScaffoldPage(content: Text('LOGIN_STUB')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          signOutProvider.overrideWithValue(() async => signedOut++),
        ],
        child: FluentApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Changer de compte'));
    await tester.pumpAndSettle();

    expect(signedOut, 1);
    expect(find.text('LOGIN_STUB'), findsOneWidget);
  });
}
