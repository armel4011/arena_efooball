import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/referral_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Lot D — Widget partagé : carte de progression parrainage à afficher
/// quand `competition.referral_quota > 0`. Utilisé sur la page détail
/// (`_GatedDetailView`) ET sur `RegistrationConfirmPage` pour gater
/// l'inscription. Le widget est purement informatif — le gating
/// d'inscription est appliqué côté `enforce_referral_quota_on_registration`
/// trigger DB de toute façon.
class ReferralProgressCard extends ConsumerWidget {
  const ReferralProgressCard({
    required this.competitionId,
    required this.referralQuota,
    super.key,
  });

  final String competitionId;
  final int referralQuota;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final eligibilityAsync =
        ref.watch(referralEligibilityProvider(competitionId));
    final codeAsync = ref.watch(myReferralCodeProvider);

    return ArenaSurface(
      accent: ArenaColors.signalBlue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArenaSectionTitle(
            l10n.referralCardTitle,
            leading: const Icon(Icons.group_outlined, size: 22),
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Text(
            l10n.referralCardDescription(referralQuota),
            style: ArenaText.body,
          ),
          const SizedBox(height: ArenaSpacing.md),
          eligibilityAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: ArenaSpacing.sm),
              child: LinearProgressIndicator(
                color: ArenaColors.signalBlue,
                backgroundColor: ArenaColors.carbon2,
                minHeight: 6,
              ),
            ),
            error: (e, _) => Text(
              l10n.referralProgressError(e),
              style: ArenaText.small.copyWith(color: ArenaColors.neonRed),
            ),
            data: (eg) => _ProgressBlock(eligibility: eg),
          ),
          const SizedBox(height: ArenaSpacing.md),
          codeAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (code) => code == null
                ? const SizedBox.shrink()
                : _ReferralCodeCopy(code: code),
          ),
        ],
      ),
    );
  }
}

class _ProgressBlock extends StatelessWidget {
  const _ProgressBlock({required this.eligibility});
  final ReferralEligibility eligibility;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final eg = eligibility;
    final ratio =
        eg.target == 0 ? 1.0 : (eg.current / eg.target).clamp(0.0, 1.0);
    final color =
        eg.eligible ? ArenaColors.statusOk : ArenaColors.signalBlue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ArenaBigValue(
              '${eg.current} / ${eg.target}',
              color: color,
              size: 40,
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: Text(
                eg.eligible
                    ? l10n.referralQuotaReached
                    : l10n.referralFriendsRemaining(eg.target - eg.current),
                style: ArenaText.h3,
              ),
            ),
          ],
        ),
        const SizedBox(height: ArenaSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: ArenaColors.carbon2,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _ReferralCodeCopy extends StatelessWidget {
  const _ReferralCodeCopy({required this.code});
  final String code;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.referralCodeCopied(code)),
        backgroundColor: ArenaColors.statusOk,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _share(AppLocalizations l10n) async {
    await Share.share(
      l10n.referralShareMessage(code),
      subject: l10n.referralShareSubject,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaSurface(
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.referralYourCodeLabel,
            style: ArenaText.bodyMuted,
          ),
          const SizedBox(height: 2),
          Text(
            code,
            style: ArenaText.invitCode.copyWith(fontSize: 22),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ArenaButton(
                  label: l10n.referralCopyButton,
                  icon: Icons.content_copy_rounded,
                  variant: ArenaButtonVariant.secondary,
                  onPressed: () => _copy(context),
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: ArenaButton(
                  label: l10n.referralShareButton,
                  icon: Icons.share_rounded,
                  onPressed: () => _share(l10n),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
