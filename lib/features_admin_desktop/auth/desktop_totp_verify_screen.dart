import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/features_admin/auth_admin/admin_auth_providers.dart';
import 'package:arena/features_admin_desktop/auth/desktop_auth_scaffold.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Vérification du 2e facteur (TOTP) au login desktop.
///
/// Accepte un code 6 chiffres (Google Authenticator) ou un backup code
/// `XXXX-XXXX`. Sur succès, [adminTotpSessionProvider] est marqué vérifié
/// et le routeur redirige vers le dashboard.
class DesktopTotpVerifyScreen extends ConsumerStatefulWidget {
  const DesktopTotpVerifyScreen({super.key});

  @override
  ConsumerState<DesktopTotpVerifyScreen> createState() =>
      _DesktopTotpVerifyScreenState();
}

class _DesktopTotpVerifyScreenState
    extends ConsumerState<DesktopTotpVerifyScreen> {
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;
    await ref.read(adminTotpVerifyControllerProvider.notifier).verify(code);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminTotpVerifyControllerProvider);
    final isLoading = state.isLoading;
    final error = state.hasError ? state.error : null;

    return DesktopAuthScaffold(
      title: 'Vérification en deux étapes',
      subtitle: 'Saisissez le code à 6 chiffres de votre application '
          "d'authentification, ou un code de secours (XXXX-XXXX).",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            InfoBar(
              title: const Text('Code refusé'),
              content: Text(arenaErrorMessage(error)),
              severity: InfoBarSeverity.error,
            ),
            const SizedBox(height: 16),
          ],
          InfoLabel(
            label: 'Code TOTP',
            child: TextBox(
              controller: _codeController,
              placeholder: '123456',
              enabled: !isLoading,
              textAlign: TextAlign.center,
              style: ArenaText.totpDigit.copyWith(
                fontSize: 38,
                letterSpacing: 14,
              ),
              padding: kDesktopFieldPadding,
              decoration: kDesktopFieldDecoration,
              foregroundDecoration: kDesktopFieldBorder,
              autofocus: true,
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: 24),
          DesktopCta(
            label: 'VÉRIFIER',
            large: true,
            busy: isLoading,
            onPressed: isLoading ? null : _submit,
          ),
          const SizedBox(height: 12),
          DesktopSwitchAccountButton(enabled: !isLoading),
        ],
      ),
    );
  }
}

/// « Changer de compte » : ferme la session ouverte par le mot de passe, sans
/// quoi le routeur ramène sur l'écran 2FA au lieu de la connexion.
class DesktopSwitchAccountButton extends ConsumerWidget {
  const DesktopSwitchAccountButton({this.enabled = true, super.key});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DesktopGhostButton(
        label: 'Changer de compte',
        icon: FluentIcons.signin,
        onPressed: !enabled
            ? null
            : () async {
                await ref.read(signOutProvider)();
                if (context.mounted) context.go(AdminDesktopRoutes.login);
              },
      );
}
