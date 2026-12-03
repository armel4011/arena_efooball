import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/payment_repository.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 4-step RGPD-compliant account deletion flow (PHASE 9.3).
///
/// 1. Warning — what the user is about to lose.
/// 2. Pending earnings check — V1.0 has no payouts yet, so this almost
///    always shows "rien à débloquer", but the screen is wired so the
///    flow stays correct once `payments` is populated in PHASE 11bis.
/// 3. Confirmation — re-enter password + literally type `SUPPRIMER`.
/// 4. Done — soft-delete row + sign-out + go home.
///
/// Soft-delete writes `account_deletion_requested_at`, `deleted_at`,
/// `account_deletion_reason`, `is_active = false`. The Edge Function
/// `cleanup_deleted_accounts` (PHASE 12.5, cron 24h) anonymises rows
/// older than 30 days.
class DeleteAccountPage extends ConsumerStatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  ConsumerState<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends ConsumerState<DeleteAccountPage> {
  int _step = 0;
  bool _hasPendingPayments = false;
  bool _checkingPayments = true;
  String? _checkError;

  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    Future.microtask(_checkPendingEarnings);
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkPendingEarnings() async {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) {
      setState(() => _checkingPayments = false);
      return;
    }
    try {
      final hasPending = await ref
          .read(paymentRepositoryProvider)
          .hasPendingPayments(profile.id);
      setState(() {
        _hasPendingPayments = hasPending;
        _checkingPayments = false;
      });
    } catch (e) {
      // Table might not exist yet on remote (PHASE 11bis). Don't block
      // the deletion flow on that — assume no pending payments.
      setState(() {
        _checkError = e.toString();
        _hasPendingPayments = false;
        _checkingPayments = false;
      });
    }
  }

  Future<void> _submit() async {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      // Compte e-mail : on revérifie le mot de passe avant toute écriture. Un
      // compte Google n'a pas de mot de passe : la session ouverte et le mot
      // à taper suffisent.
      if (!profile.isSsoAccount) {
        await Supabase.instance.client.auth.signInWithPassword(
          email: profile.email,
          password: _passwordCtrl.text,
        );
      }
      await ref.read(profileRepositoryProvider).requestAccountDeletion(
            id: profile.id,
            reason: _reasonCtrl.text.trim().isEmpty
                ? null
                : _reasonCtrl.text.trim(),
          );
      await ref.read(signOutProvider)();
      if (mounted) {
        setState(() => _step = 3);
      }
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _submitError = switch (e) {
            // Garde serveur : argent en attente (paiement, remboursement, gain).
            PostgrestException(code: 'AR002') =>
              l10n.deleteAccountHasPendingBody,
            AuthException() => l10n.deleteAccountWrongPassword,
            _ => e.toString(),
          };
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stepLabels = <String>[
      l10n.deleteAccountStepWarning,
      l10n.deleteAccountStepPendingEarnings,
      l10n.deleteAccountStepConfirmation,
      l10n.deleteAccountStepDone,
    ];
    final stepNum = (_step + 1).toString().padLeft(2, '0');
    return Scaffold(
      appBar: ArenaAppBar(
        title: l10n.deleteAccountAppBarTitle,
        showBack: _step != 3,
        onBack: _step == 3
            ? null
            : () {
                if (_step == 0) {
                  context.pop();
                } else {
                  setState(() => _step--);
                }
              },
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StepIndicator(current: _step),
                const SizedBox(height: ArenaSpacing.sm),
                // Caption rouge "ÉTAPE 03/04 · CONFIRMATION"
                // (maquette #27 `m-text-caption color: var(--neon-red)`).
                Text(
                  l10n.deleteAccountStepCaption(stepNum, stepLabels[_step]),
                  style: ArenaText.section.copyWith(color: ArenaColors.neonRed),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    return switch (_step) {
      0 => _StepWarning(onContinue: () => setState(() => _step = 1)),
      1 => _StepPending(
          checking: _checkingPayments,
          hasPending: _hasPendingPayments,
          checkError: _checkError,
          onContinue: () => setState(() => _step = 2),
        ),
      2 => _StepConfirm(
          needsPassword:
              !(ref.read(currentProfileProvider).valueOrNull?.isSsoAccount ??
                  false),
          passwordCtrl: _passwordCtrl,
          confirmCtrl: _confirmCtrl,
          reasonCtrl: _reasonCtrl,
          submitting: _submitting,
          error: _submitError,
          onSubmit: _submit,
        ),
      _ => const _StepDone(),
    };
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == 3 ? 0 : ArenaSpacing.xs),
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: i <= current
                      ? ArenaColors.danger
                      : ArenaColors.surfaceLight,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StepWarning extends StatelessWidget {
  const _StepWarning({required this.onContinue});
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Gros texte : une colonne, pour ne pas couper les mots.
    final columns = MediaQuery.textScalerOf(context).scale(10) > 12 ? 1 : 2;
    final losses = <(IconData, String)>[
      (Icons.history, l10n.deleteAccountLossHistory),
      (Icons.emoji_events_outlined, l10n.deleteAccountLossBadges),
      (Icons.chat_bubble_outline, l10n.deleteAccountLossChats),
      (Icons.payments_outlined, l10n.deleteAccountLossPaymentMethods),
    ];
    return ListView(
      children: [
        const Center(child: ArenaOrb(asset: ArenaVisuals.shield, size: 190)),
        UltraTitle(l10n.deleteAccountIrreversibleTitle, size: 48),
        const SizedBox(height: ArenaSpacing.md),
        Text(
          l10n.deleteAccountLossIntro,
          style: ArenaText.body.copyWith(fontSize: 14),
        ),
        const SizedBox(height: ArenaSpacing.md),
        for (var i = 0; i < losses.length; i += columns) ...[
          if (i > 0) const SizedBox(height: ArenaSpacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + columns; j++) ...[
                  if (j > i) const SizedBox(width: ArenaSpacing.sm),
                  Expanded(
                    child: _LossTile(icon: losses[j].$1, label: losses[j].$2),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: ArenaSpacing.md),
        Text(
          l10n.deleteAccountRetentionNotice,
          style: ArenaTypography.bodySmall,
        ),
        const SizedBox(height: ArenaSpacing.xl),
        ArenaButton(
          label: l10n.deleteAccountUnderstandContinue,
          variant: ArenaButtonVariant.danger,
          size: ArenaButtonSize.large,
          fullWidth: true,
          onPressed: onContinue,
        ),
      ],
    );
  }
}

class _LossTile extends StatelessWidget {
  const _LossTile({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => UltraEdgeCard(
        accent: ArenaColors.danger,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 28, color: ArenaColors.danger),
            const SizedBox(height: ArenaSpacing.sm),
            Text(label, style: ArenaText.body.copyWith(fontSize: 13)),
          ],
        ),
      );
}

/// Étape « constat » : icône lumineuse, titre géant, texte, bouton en bas.
class _StatusStep extends StatelessWidget {
  const _StatusStep({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.action,
    this.note,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final String? note;
  final Widget action;

  @override
  Widget build(BuildContext context) => UltraFillScroll(
        padding: EdgeInsets.zero,
        children: [
          const Spacer(),
          UltraPulse(icon: icon, color: color),
          const SizedBox(height: ArenaSpacing.lg),
          UltraTitle(
            title,
            size: 48,
            color: color,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text(
            body,
            textAlign: TextAlign.center,
            style: ArenaTypography.bodyMedium,
          ),
          if (note != null) ...[
            const SizedBox(height: ArenaSpacing.md),
            Text(
              note!,
              style: ArenaTypography.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          const Spacer(),
          const SizedBox(height: ArenaSpacing.lg),
          action,
        ],
      );
}

class _StepPending extends StatelessWidget {
  const _StepPending({
    required this.checking,
    required this.hasPending,
    required this.checkError,
    required this.onContinue,
  });
  final bool checking;
  final bool hasPending;
  final String? checkError;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (checking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (hasPending) {
      return _StatusStep(
        icon: Icons.payments,
        color: ArenaColors.warning,
        title: l10n.deleteAccountHasPendingTitle,
        body: l10n.deleteAccountHasPendingBody,
        action: ArenaButton(
          label: l10n.deleteAccountBack,
          variant: ArenaButtonVariant.secondary,
          fullWidth: true,
          onPressed: () => context.pop(),
        ),
      );
    }
    return _StatusStep(
      icon: Icons.check_circle_outline,
      color: ArenaColors.success,
      title: l10n.deleteAccountNoPendingTitle,
      body: l10n.deleteAccountNoPendingBody,
      note: checkError == null
          ? null
          : l10n.deleteAccountCheckErrorNote(checkError!),
      action: ArenaButton(
        label: l10n.deleteAccountContinue,
        variant: ArenaButtonVariant.danger,
        size: ArenaButtonSize.large,
        fullWidth: true,
        onPressed: onContinue,
      ),
    );
  }
}

class _StepConfirm extends StatefulWidget {
  const _StepConfirm({
    required this.needsPassword,
    required this.passwordCtrl,
    required this.confirmCtrl,
    required this.reasonCtrl,
    required this.submitting,
    required this.error,
    required this.onSubmit,
  });
  final bool needsPassword;
  final TextEditingController passwordCtrl;
  final TextEditingController confirmCtrl;
  final TextEditingController reasonCtrl;
  final bool submitting;
  final String? error;
  final VoidCallback onSubmit;

  @override
  State<_StepConfirm> createState() => _StepConfirmState();
}

class _StepConfirmState extends State<_StepConfirm> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final confirmWord = l10n.deleteAccountConfirmWord;
    final canSubmit =
        (!widget.needsPassword || widget.passwordCtrl.text.length >= 8) &&
        widget.confirmCtrl.text.trim().toUpperCase() == confirmWord &&
        !widget.submitting;

    return ListView(
      children: [
        UltraTitle(
          l10n.deleteAccountConfirmTitle,
          size: 48,
          color: ArenaColors.danger,
        ),
        const SizedBox(height: ArenaSpacing.lg),
        if (widget.needsPassword) ...[
          ArenaTextField(
            label: l10n.deleteAccountPasswordLabel,
            controller: widget.passwordCtrl,
            obscureText: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: ArenaSpacing.md),
        ],
        ArenaTextField(
          label: l10n.deleteAccountTypeToConfirmLabel(confirmWord),
          controller: widget.confirmCtrl,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z]')),
          ],
          onChanged: (_) => setState(() {}),
          autofocus: false,
        ),
        const SizedBox(height: ArenaSpacing.md),
        ArenaTextField(
          label: l10n.deleteAccountReasonLabel,
          controller: widget.reasonCtrl,
          maxLines: 3,
          minLines: 2,
        ),
        if (widget.error != null) ...[
          const SizedBox(height: ArenaSpacing.md),
          ArenaNotice(
            color: ArenaColors.danger,
            icon: Icons.error_outline,
            message: widget.error,
          ),
        ],
        const SizedBox(height: ArenaSpacing.xl),
        ArenaButton(
          label: l10n.deleteAccountDeletePermanently,
          variant: ArenaButtonVariant.danger,
          isLoading: widget.submitting,
          fullWidth: true,
          onPressed: canSubmit ? widget.onSubmit : null,
        ),
      ],
    );
  }
}

class _StepDone extends StatelessWidget {
  const _StepDone();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _StatusStep(
      icon: Icons.check_circle,
      color: ArenaColors.success,
      title: l10n.deleteAccountDoneTitle,
      body: l10n.deleteAccountDoneBody,
      action: ArenaButton(
        label: l10n.deleteAccountBackToHome,
        size: ArenaButtonSize.large,
        fullWidth: true,
        onPressed: () => context.go(UserRoutes.splash),
      ),
    );
  }
}
