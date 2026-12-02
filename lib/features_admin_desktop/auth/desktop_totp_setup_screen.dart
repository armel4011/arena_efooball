import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/features_admin/auth_admin/admin_auth_providers.dart';
import 'package:arena/features_admin_desktop/auth/desktop_auth_scaffold.dart';
import 'package:arena/features_admin_desktop/auth/desktop_totp_verify_screen.dart'
    show DesktopSwitchAccountButton;
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Enrôlement TOTP au premier login admin sur desktop.
///
/// 3 étapes pilotées par [adminTotpSetupControllerProvider] :
///  1. `challenge == null`   → bouton « Générer le QR code »
///  2. `challenge != null`   → QR + secret manuel + champ code
///  3. `backupCodes != null` → affichage des codes de secours
class DesktopTotpSetupScreen extends ConsumerStatefulWidget {
  const DesktopTotpSetupScreen({super.key});

  @override
  ConsumerState<DesktopTotpSetupScreen> createState() =>
      _DesktopTotpSetupScreenState();
}

class _DesktopTotpSetupScreenState
    extends ConsumerState<DesktopTotpSetupScreen> {
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminTotpSetupControllerProvider);
    final isLoading = state.isLoading;
    final error = state.hasError ? state.error : null;
    final setup = state.valueOrNull;

    final challenge = setup?.challenge;
    final backupCodes = setup?.backupCodes;

    return DesktopAuthScaffold(
      title: 'Activer la double authentification',
      subtitle: backupCodes != null
          ? 'Conservez ces codes de secours en lieu sûr — ils ne seront '
              'plus jamais affichés.'
          : 'Le 2FA est obligatoire pour tous les comptes admin.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            InfoBar(
              title: const Text('Erreur'),
              content: Text(arenaErrorMessage(error)),
              severity: InfoBarSeverity.error,
            ),
            const SizedBox(height: 16),
          ],

          // ─── Étape 3 : codes de secours ────────────────────────────
          if (backupCodes != null) ...[
            DesktopUltraCard(
              accent: ArenaColors.statusWarn,
              child: Wrap(
                spacing: 24,
                runSpacing: 10,
                children: [
                  for (final code in backupCodes)
                    Text(code, style: ArenaText.monoLg),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: DesktopGhostButton(
                    label: 'Copier les codes',
                    icon: FluentIcons.copy,
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: backupCodes.join('\n')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DesktopCta(
                    label: "J'AI SAUVEGARDÉ MES CODES",
                    color: ArenaColors.statusOk,
                    // La session TOTP est déjà marquée vérifiée par verify() —
                    // on rejoint simplement le dashboard.
                    onPressed: () => context.go(AdminDesktopRoutes.dashboard),
                  ),
                ),
              ],
            ),
          ]

          // ─── Étape 2 : QR + vérification ──────────────────────────
          else if (challenge != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
                    boxShadow: ArenaUltra.glow(
                      FluentTheme.of(context).accentColor.normal,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: QrImageView(
                      data: challenge.otpauthUri,
                      size: 200,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InfoLabel(
                        label: 'Secret (saisie manuelle)',
                        child: TextBox(
                          readOnly: true,
                          padding: kDesktopFieldPadding,
                          decoration: kDesktopFieldDecoration,
                          foregroundDecoration: kDesktopFieldBorder,
                          controller:
                              TextEditingController(text: challenge.secret),
                        ),
                      ),
                      const SizedBox(height: 16),
                      InfoLabel(
                        label: 'Premier code à 6 chiffres',
                        child: TextBox(
                          controller: _codeController,
                          placeholder: '123456',
                          enabled: !isLoading,
                          padding: kDesktopFieldPadding,
                          decoration: kDesktopFieldDecoration,
                          foregroundDecoration: kDesktopFieldBorder,
                          onSubmitted: (_) => ref
                              .read(adminTotpSetupControllerProvider.notifier)
                              .verify(_codeController.text.trim()),
                        ),
                      ),
                      const SizedBox(height: 20),
                      DesktopCta(
                        label: 'ACTIVER LE 2FA',
                        large: true,
                        busy: isLoading,
                        onPressed: isLoading
                            ? null
                            : () => ref
                                .read(adminTotpSetupControllerProvider.notifier)
                                .verify(_codeController.text.trim()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ]

          // ─── Étape 1 : demander le challenge ───────────────────────
          else
            DesktopCta(
              label: 'GÉNÉRER LE QR CODE',
              large: true,
              busy: isLoading,
              onPressed: isLoading
                  ? null
                  : () => ref
                      .read(adminTotpSetupControllerProvider.notifier)
                      .requestChallenge(),
            ),

          // Masqué une fois les codes affichés : il faut d'abord les noter.
          if (backupCodes == null) ...[
            const SizedBox(height: 12),
            DesktopSwitchAccountButton(enabled: !isLoading),
          ],
        ],
      ),
    );
  }
}
