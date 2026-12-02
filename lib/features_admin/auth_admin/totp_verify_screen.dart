import 'dart:async';
import 'dart:math' as math;

import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/auth_failure.dart';
import 'package:arena/features_admin/auth_admin/admin_auth_providers.dart';
import 'package:arena/features_admin/auth_admin/login_admin_screen.dart'
    show LoginAdminScreen;
import 'package:arena/features_admin/auth_admin/widgets/totp_cells.dart';
import 'package:arena/features_shared/auth_common/auth_failure_message.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_error_banner.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// PHASE 2bis sub-flow B.4 — TOTP verify at login.
///
/// Reached after [LoginAdminScreen] succeeds with email + password and
/// the admin has `totp_enabled = true` already. Backup-code fallback is
/// still wired but currently routes to a placeholder (PHASE 2bis backend).
class TotpVerifyScreen extends ConsumerStatefulWidget {
  const TotpVerifyScreen({super.key});

  @override
  ConsumerState<TotpVerifyScreen> createState() => _TotpVerifyScreenState();
}

class _TotpVerifyScreenState extends ConsumerState<TotpVerifyScreen> {
  final _codeCtrl = TextEditingController();
  final _codeFocus = FocusNode();
  Timer? _ticker;

  /// Seconds left in the current 30s TOTP window.
  int _secondsLeft = 30;

  /// Failed attempt count for this session (UI only — server-side lock
  /// happens in the Edge Function once it lands).
  int _attempts = 0;

  @override
  void initState() {
    super.initState();
    _codeCtrl.addListener(_onCodeChanged);
    _startTicker();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _codeFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _codeCtrl
      ..removeListener(_onCodeChanged)
      ..dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startTicker() {
    _resetWindow();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _secondsLeft = _secondsLeft <= 1 ? 30 : _secondsLeft - 1;
      });
    });
  }

  void _resetWindow() {
    // TOTP codes typically refresh every 30s aligned on unix epoch.
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    _secondsLeft = 30 - (now % 30);
  }

  void _onCodeChanged() {
    setState(() {});
    if (_codeCtrl.text.length == 6) {
      _submit();
    }
  }

  Future<void> _submit() async {
    if (_codeCtrl.text.length != 6) return;
    FocusScope.of(context).unfocus();
    await ref
        .read(adminTotpVerifyControllerProvider.notifier)
        .verify(_codeCtrl.text);
    if (!mounted) return;
    final state = ref.read(adminTotpVerifyControllerProvider);
    if (state.value != null) {
      context.go(AdminRoutes.home);
    } else if (state.hasError) {
      setState(() {
        _attempts++;
        _codeCtrl.clear();
      });
      _codeFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminTotpVerifyControllerProvider);
    final isLoading = state.isLoading;
    final errorMessage =
        state.hasError ? authFailureToMessage(_asFailure(state.error)) : null;

    return Scaffold(
      appBar: ArenaAppBar(
        title: 'Vérification 2FA',
        // La session ouverte par le mot de passe ramènerait ici : on la
        // ferme d'abord, sinon le retour vers la connexion est sans effet.
        onBack: _leave,
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ExpiryDial(secondsLeft: _secondsLeft),
                const SizedBox(height: ArenaSpacing.lg),
                ArenaChromeText(
                  'CODE À 6 CHIFFRES',
                  style: ArenaText.display.copyWith(fontSize: 48),
                  textAlign: TextAlign.center,
                  fit: true,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Text(
                  "OUVRE TON APP D'AUTHENTIFICATION",
                  style: ArenaText.body,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                TotpCells(
                  controller: _codeCtrl,
                  focusNode: _codeFocus,
                  enabled: !isLoading,
                  autofocus: true,
                  label: 'CODE À 6 CHIFFRES',
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: ArenaSpacing.sm),
                  ArenaErrorBanner(message: errorMessage),
                ],
                const SizedBox(height: ArenaSpacing.lg),
                ArenaButton(
                  label: 'VÉRIFIER',
                  fullWidth: true,
                  size: ArenaButtonSize.large,
                  isLoading: isLoading,
                  onPressed: _submit,
                ),
                const SizedBox(height: ArenaSpacing.md),
                _AttemptsCard(attempts: _attempts),
                const SizedBox(height: ArenaSpacing.sm),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: isLoading ? null : _backupCodeStub,
                      child: const Text('🔑 Utiliser un backup code'),
                    ),
                    TextButton(
                      onPressed: isLoading ? null : _lostDeviceStub,
                      child: Text(
                        "😱 J'ai perdu mon device",
                        style: ArenaText.body,
                      ),
                    ),
                  ],
                ),
                // Bypass dev-only : evite la re-verification 2FA a chaque
                // cold-start pendant le dev. Cache en release (kDebugMode).
                if (kDebugMode)
                  Center(
                    child: TextButton(
                      onPressed: isLoading ? null : _devBypass,
                      child: Text(
                        '⚠ Continuer (DEV — bypass 2FA)',
                        style: ArenaText.small.copyWith(
                          color: ArenaColors.warning,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Marque la session comme verifiee sans code (dev uniquement) et file
  /// au dashboard — la garde du router exige `verified == user.id`.
  void _devBypass() {
    final uid = ref.read(currentSessionProvider)?.user.id;
    if (uid != null) {
      ref.read(adminTotpSessionProvider.notifier).markVerified(uid);
    }
    context.go(AdminRoutes.home);
  }

  Future<void> _leave() async {
    await ref.read(signOutProvider)();
    if (mounted) context.go(AdminRoutes.login);
  }

  void _backupCodeStub() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Récupération par code backup : PHASE 2bis backend '
          '(Edge Function pending).',
        ),
      ),
    );
  }

  void _lostDeviceStub() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Contacte ton super-admin : il peut réinitialiser ta 2FA '
          'depuis la console.',
        ),
      ),
    );
  }
}

/// Cadran : 60 traits, allumés au prorata du temps restant.
class _ExpiryDial extends StatelessWidget {
  const _ExpiryDial({required this.secondsLeft});
  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final mm = (secondsLeft ~/ 60).toString().padLeft(2, '0');
    final ss = (secondsLeft % 60).toString().padLeft(2, '0');
    return Center(
      child: CustomPaint(
        painter: _DialPainter(
          lit: secondsLeft * 2,
          color: Theme.of(context).colorScheme.primary,
        ),
        child: SizedBox.square(
          dimension: 168,
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ArenaChromeText(
                    '$mm:$ss',
                    style: ArenaText.display.copyWith(fontSize: 68),
                  ),
                  const SizedBox(height: ArenaSpacing.xs),
                  Text('⏱ Code expire dans', style: ArenaText.body),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter({required this.lit, required this.color});
  final int lit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi / 30 - math.pi / 2;
      final dir = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + dir * (outer - (i % 5 == 0 ? 15 : 9)),
        center + dir * outer,
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = i < lit ? color : ArenaColors.steel,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.lit != lit || old.color != color;
}

class _AttemptsCard extends StatelessWidget {
  const _AttemptsCard({required this.attempts});
  final int attempts;

  @override
  Widget build(BuildContext context) => ArenaNotice(
        color: ArenaColors.warning,
        icon: Icons.lock_clock,
        message:
            'Tentatives ${attempts.clamp(0, 3)}/3 · Lock 5 min après 3 échecs',
      );
}

AuthFailure _asFailure(Object? error) {
  if (error is AuthFailure) return error;
  return UnknownAuthFailure(error);
}

// _ErrorBanner factorisé → ArenaErrorBanner (features_shared/widgets).
