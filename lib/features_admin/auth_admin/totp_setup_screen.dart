import 'dart:async';

import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/auth_failure.dart';
import 'package:arena/features_admin/auth_admin/admin_auth_providers.dart';
import 'package:arena/features_admin/auth_admin/widgets/totp_cells.dart';
import 'package:arena/features_shared/auth_common/auth_failure_message.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_error_banner.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// PHASE 2bis sub-flow B.3 — TOTP setup at first login.
///
/// Flow :
/// 1. On mount, ask the controller for a fresh challenge (QR + secret).
/// 2. User scans the QR with Google Authenticator.
/// 3. User types the 6-digit code → controller verifies → backup codes
///    are returned and shown ONCE.
/// 4. User must check "I saved my codes" before continuing to dashboard.
class TotpSetupScreen extends ConsumerStatefulWidget {
  const TotpSetupScreen({super.key});

  @override
  ConsumerState<TotpSetupScreen> createState() => _TotpSetupScreenState();
}

class _TotpSetupScreenState extends ConsumerState<TotpSetupScreen> {
  final _codeCtrl = TextEditingController();
  bool _backupAcknowledged = false;

  @override
  void initState() {
    super.initState();
    // Fire once after the first build so Riverpod has a chance to set up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(adminTotpSetupControllerProvider.notifier).requestChallenge();
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  /// `verify-totp-setup` a flippé `totp_enabled=true` côté serveur, mais le
  /// profil en cache (`currentProfileProvider`) dit encore `false` → le guard
  /// du router rebondirait vers cet écran. On invalide le provider et on
  /// attend la ré-émission du profil frais (`totpEnabled=true`) AVANT de
  /// naviguer, sinon boucle de redirection. Timeout de garde si le réseau
  /// traîne : on navigue quand même, le guard se stabilisera au refresh.
  Future<void> _leave() async {
    await ref.read(signOutProvider)();
    if (mounted) context.go(AdminRoutes.login);
  }

  Future<void> _finishSetup() async {
    ref.invalidate(currentProfileProvider);
    final ready = Completer<void>();
    final sub = ref.listenManual<AsyncValue<Profile?>>(
      currentProfileProvider,
      (_, next) {
        if ((next.valueOrNull?.totpEnabled ?? false) && !ready.isCompleted) {
          ready.complete();
        }
      },
      fireImmediately: true,
    );
    try {
      await ready.future.timeout(const Duration(seconds: 8));
    } catch (_) {
      // Réseau lent/offline — on continue, le guard re-évaluera au refresh.
    } finally {
      sub.close();
    }
    if (mounted) context.go(AdminRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminTotpSetupControllerProvider);
    final isLoading = state.isLoading;
    final value = state.value;
    final errorMessage =
        state.hasError ? authFailureToMessage(_asFailure(state.error)) : null;

    final challenge = value?.challenge;
    final backupCodes = value?.backupCodes;
    final showBackup = backupCodes != null && backupCodes.isNotEmpty;

    return Scaffold(
      // Retour = changer de compte (déconnexion). Masqué une fois les codes de
      // secours affichés : il faut d'abord confirmer les avoir notés.
      appBar: ArenaAppBar(
        title: 'Configurer 2FA',
        showBack: !showBackup,
        onBack: _leave,
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            child: showBackup
                ? _BackupCodesView(
                    codes: backupCodes,
                    acknowledged: _backupAcknowledged,
                    onAck: (v) => setState(() => _backupAcknowledged = v),
                    onContinue: _backupAcknowledged ? _finishSetup : null,
                  )
                : _SetupView(
                    challenge: challenge,
                    isLoading: isLoading && challenge == null,
                    isVerifying: isLoading && challenge != null,
                    errorMessage: errorMessage,
                    codeCtrl: _codeCtrl,
                    onVerify: () {
                      if (_codeCtrl.text.length != 6) return;
                      ref
                          .read(adminTotpSetupControllerProvider.notifier)
                          .verify(_codeCtrl.text);
                    },
                    onRetry: () => ref
                        .read(adminTotpSetupControllerProvider.notifier)
                        .requestChallenge(),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SetupView extends StatelessWidget {
  const _SetupView({
    required this.challenge,
    required this.isLoading,
    required this.isVerifying,
    required this.errorMessage,
    required this.codeCtrl,
    required this.onVerify,
    required this.onRetry,
  });

  final TotpSetupChallenge? challenge;
  final bool isLoading;
  final bool isVerifying;
  final String? errorMessage;
  final TextEditingController codeCtrl;
  final VoidCallback onVerify;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (challenge == null && errorMessage != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: ArenaSpacing.lg),
          ArenaErrorBanner(message: errorMessage!),
          const SizedBox(height: ArenaSpacing.md),
          ArenaButton(
            label: 'RÉESSAYER',
            fullWidth: true,
            onPressed: onRetry,
          ),
        ],
      );
    }
    if (challenge == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TotpStepper(currentStep: 1),
        const SizedBox(height: ArenaSpacing.md),
        ArenaChromeText(
          'SCANNE LE QR CODE',
          style: ArenaText.display.copyWith(fontSize: 48),
          textAlign: TextAlign.center,
          fit: true,
        ),
        const SizedBox(height: ArenaSpacing.lg),
        const _StepTitle(number: '1', label: 'INSTALLE TON APP TOTP'),
        const SizedBox(height: ArenaSpacing.sm),
        Text(
          'AVEC GOOGLE AUTHENTICATOR · AUTHY · 1PASSWORD',
          style: ArenaText.h3,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        Text(
          'Disponible sur Google Play et App Store. Tu peux aussi'
          ' utiliser Authy ou Microsoft Authenticator.',
          style: ArenaText.body,
        ),
        const SizedBox(height: ArenaSpacing.lg),
        const _StepTitle(number: '2', label: 'SCANNE CE QR CODE'),
        const SizedBox(height: ArenaSpacing.md),
        Center(
          child: Container(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
              boxShadow: ArenaUltra.glow(Theme.of(context).colorScheme.primary),
            ),
            child: QrImageView(
              data: challenge!.otpauthUri,
              size: 200,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: ArenaSpacing.lg),
        ArenaSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Ou entre ce code manuellement :', style: ArenaText.body),
              const SizedBox(height: ArenaSpacing.xs),
              SelectableText(
                challenge!.secret,
                style: ArenaText.mono.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ArenaSpacing.lg),
        const _StepTitle(number: '3', label: 'ENTRE LE CODE À 6 CHIFFRES'),
        const SizedBox(height: ArenaSpacing.md),
        TotpCells(
          label: 'CODE TOTP',
          controller: codeCtrl,
          textInputAction: TextInputAction.done,
          enabled: !isVerifying,
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: ArenaSpacing.sm),
          ArenaErrorBanner(message: errorMessage!),
        ],
        const SizedBox(height: ArenaSpacing.lg),
        ArenaButton(
          label: 'VÉRIFIER & ACTIVER',
          fullWidth: true,
          size: ArenaButtonSize.large,
          isLoading: isVerifying,
          onPressed: onVerify,
        ),
      ],
    );
  }
}

class _BackupCodesView extends StatelessWidget {
  const _BackupCodesView({
    required this.codes,
    required this.acknowledged,
    required this.onAck,
    required this.onContinue,
  });

  final List<String> codes;
  final bool acknowledged;
  final ValueChanged<bool> onAck;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TotpStepper(currentStep: 3),
        const SizedBox(height: ArenaSpacing.md),
        ArenaChromeText(
          'CODES DE RÉCUPÉRATION',
          style: ArenaText.display.copyWith(fontSize: 48),
          textAlign: TextAlign.center,
          fit: true,
        ),
        const SizedBox(height: ArenaSpacing.lg),
        ArenaNotice(
          color: ArenaColors.warning,
          title: '🔑 10 codes de récupération',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: ArenaSpacing.sm),
              _BackupCodesGrid(codes: codes),
              const SizedBox(height: ArenaSpacing.md),
              Text(
                "Note-les ailleurs ! Sans eux, perdre ton tel = perdre l'accès.",
                style: ArenaText.body,
              ),
            ],
          ),
        ),
        const SizedBox(height: ArenaSpacing.md),
        ArenaButton(
          label: '📋 COPIER · 📥 PDF',
          fullWidth: true,
          variant: ArenaButtonVariant.secondary,
          onPressed: () => _copyAll(context, codes),
        ),
        const SizedBox(height: ArenaSpacing.md),
        ArenaSurface(
          padding: EdgeInsets.zero,
          child: CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            value: acknowledged,
            onChanged: (v) => onAck(v ?? false),
            title: Text(
              "J'ai sauvegardé mes codes en lieu sûr",
              style: ArenaText.h3,
            ),
          ),
        ),
        const SizedBox(height: ArenaSpacing.lg),
        ArenaButton(
          label: 'CONTINUER →',
          fullWidth: true,
          size: ArenaButtonSize.large,
          onPressed: onContinue,
        ),
      ],
    );
  }

  static Future<void> _copyAll(BuildContext context, List<String> codes) async {
    await Clipboard.setData(ClipboardData(text: codes.join('\n')));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Codes copiés dans le presse-papier.')),
    );
  }
}

class _BackupCodesGrid extends StatelessWidget {
  const _BackupCodesGrid({required this.codes});
  final List<String> codes;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: ArenaSpacing.sm,
        crossAxisSpacing: ArenaSpacing.sm,
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(20) + 4,
      ),
      itemCount: codes.length,
      itemBuilder: (_, i) => SelectableText(
        codes[i],
        style: ArenaText.mono,
      ),
    );
  }
}

/// Numéro d'étape géant suivi de son titre.
class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.number, required this.label});
  final String number;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          ArenaChromeText(
            number,
            style: ArenaText.display.copyWith(fontSize: 52),
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: ArenaSpacing.lg),
          Expanded(
            child: ArenaChromeText(label, style: ArenaText.h1, fit: true),
          ),
        ],
      );
}

class _TotpStepper extends StatelessWidget {
  const _TotpStepper({required this.currentStep});

  /// 0-based index of the currently-active step (0..3).
  final int currentStep;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (i) {
        final isDone = i < currentStep;
        final isActive = i == currentStep;
        final color = isActive
            ? Theme.of(context).colorScheme.primary
            : isDone
                ? ArenaColors.bone
                : ArenaColors.silverDim;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Container(
            width: isActive ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
      }),
    );
  }
}

AuthFailure _asFailure(Object? error) {
  if (error is AuthFailure) return error;
  return UnknownAuthFailure(error);
}

// _ErrorBanner factorisé → ArenaErrorBanner (features_shared/widgets).
