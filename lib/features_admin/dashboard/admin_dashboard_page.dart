import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/admin_audit_log.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_kpis_repository.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_stats.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · A6 — admin home / KPI dashboard.
///
/// KPIs come from [adminKpisProvider] (live counts of competitions /
/// matches / disputes / pending payouts). The activity feed reads the
/// last 5 admin actions from `admin_audit_log`. Quick actions route
/// to the relevant section. The two alert cards stay heuristic for
/// now — a proper "stale dispute" / "old payout" gating belongs in
/// a future ranking query.
///
/// Maps to screen A6 of `arena_v2.html`.
class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kpis = ref.watch(adminKpisProvider);
    final recent = ref.watch(
      adminAuditLogProvider(const AdminAuditLogFilter(periodDays: 7)),
    );
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final isSuperAdmin = profile?.isSuperAdmin ?? false;
    final accent = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: ArenaAppBar(
        title: '🛡 CONTROL',
        showBack: false,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.account_circle_outlined,
              color: ArenaColors.bone,
              size: 22,
            ),
            tooltip: 'Mon profil',
            onPressed: () => context.push(AdminRoutes.profile),
          ),
          IconButton(
            icon: const Icon(
              Icons.logout,
              color: ArenaColors.bone,
              size: 20,
            ),
            tooltip: 'Déconnexion',
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Se déconnecter ?'),
                  content: const Text(
                    "Tu reviendras à l'écran de login admin.",
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Annuler'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(
                        'Déconnexion',
                        style: ArenaText.button.copyWith(
                          color: ArenaColors.neonRed,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              if (confirmed ?? false) {
                await ref.read(signOutProvider)();
              }
            },
          ),
        ],
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        image: ArenaVisuals.shield,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              ref
                ..invalidate(adminKpisProvider)
                ..invalidate(adminAuditLogProvider)
                ..invalidate(freeRewardCreditStatsProvider);
            },
            child: ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                ArenaSectionTitle('⚡ KPIs LIVE', color: accent),
                const SizedBox(height: ArenaSpacing.sm),
                _KpiGrid(kpis: kpis).animate().fadeIn(
                      duration: ArenaDurations.medium,
                    ),
                const SizedBox(height: ArenaSpacing.md),
                _PayoutsKpi(kpis: kpis).animate(delay: 100.ms).fadeIn(
                      duration: ArenaDurations.medium,
                    ),
                const SizedBox(height: ArenaSpacing.lg),
                // Solde de compétitions gratuites (pays de l'admin).
                FreeCreditsStatsCard(
                  onTap: isSuperAdmin
                      ? () => context.push(AdminRoutes.superFreeCredits)
                      : null,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                ArenaSectionTitle('🚨 ALERTES', color: accent),
                const SizedBox(height: ArenaSpacing.sm),
                _AlertCards(kpis: kpis)
                    .animate(delay: 200.ms)
                    .fadeIn(duration: ArenaDurations.medium),
                const SizedBox(height: ArenaSpacing.lg),
                ArenaSectionTitle('⚡ ACTIONS RAPIDES', color: accent),
                const SizedBox(height: ArenaSpacing.sm),
                if (adminCanSection(profile, 'competitions')) ...[
                  ArenaButton(
                    label: '+ NOUVELLE COMPÉTITION',
                    size: ArenaButtonSize.large,
                    fullWidth: true,
                    onPressed: () =>
                        context.push(AdminRoutes.competitionsCreate),
                  ),
                  const SizedBox(height: ArenaSpacing.md),
                ],
                _ActionGrid(
                  children: [
                    if (adminCanSection(profile, 'competitions'))
                      _ActionTile(
                        label: 'VOIR LES COMPÉTITIONS',
                        icon: Icons.emoji_events,
                        color: ArenaColors.tierGoldWarm,
                        onTap: () => context.push(AdminRoutes.competitions),
                      ),
                    if (adminCanSection(profile, 'matches'))
                      _ActionTile(
                        label: 'VOIR LES MATCHS',
                        icon: Icons.sports_esports,
                        onTap: () => context.push(AdminRoutes.matches),
                      ),
                    if (adminCanSection(profile, 'streams'))
                      _ActionTile(
                        label: 'MODÉRATION STREAMS',
                        icon: Icons.live_tv,
                        color: accent,
                        onTap: () => context.push(AdminRoutes.streams),
                      ),
                    if (adminCanSection(profile, 'disputes'))
                      _ActionTile(
                        label: 'LITIGES',
                        icon: Icons.gavel,
                        color: ArenaColors.statusWarn,
                        onTap: () => context.push(AdminRoutes.disputesList),
                      ),
                    if (adminCanSection(profile, 'payouts'))
                      _ActionTile(
                        label: 'LOTS PHYSIQUES',
                        icon: Icons.card_giftcard,
                        color: ArenaColors.tierGoldWarm,
                        onTap: () => context.push(AdminRoutes.giftClaims),
                      ),
                    if (adminCanSection(profile, 'recordings'))
                      _ActionTile(
                        label: 'ENREGISTREMENTS',
                        icon: Icons.videocam,
                        color: ArenaColors.statusOk,
                        onTap: () => context.push(AdminRoutes.recordings),
                      ),
                    if (adminCanSection(profile, 'audit'))
                      _ActionTile(
                        label: "JOURNAL D'AUDIT",
                        icon: Icons.receipt_long,
                        color: ArenaText.bodyMuted.color,
                        onTap: () => context.push(AdminRoutes.auditLog),
                      ),
                  ],
                ),
                if (isSuperAdmin) ...[
                  const SizedBox(height: ArenaSpacing.lg),
                  const ArenaSectionTitle(
                    '👑 SUPER-ADMIN',
                    color: ArenaColors.tierGoldWarm,
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  _ActionGrid(
                    children: [
                      _ActionTile(
                        label: 'DASHBOARD SUPER-ADMIN',
                        icon: Icons.dashboard,
                        color: ArenaColors.tierGoldWarm,
                        onTap: () => context.push(AdminRoutes.superDashboard),
                      ),
                      if (adminCanSection(profile, 'users'))
                        _ActionTile(
                          label: 'GESTION UTILISATEURS',
                          icon: Icons.group,
                          onTap: () => context.push(AdminRoutes.superUsers),
                        ),
                      if (adminCanSection(profile, 'invitations'))
                        _ActionTile(
                          label: 'INVITATIONS ADMIN',
                          icon: Icons.mail,
                          onTap: () => context.push(AdminRoutes.superInvitations),
                        ),
                      if (adminCanSection(profile, 'payments'))
                        _ActionTile(
                          label: 'VALIDER PAIEMENTS',
                          icon: Icons.payments,
                          color: accent,
                          onTap: () => context.push(AdminRoutes.superPaymentsValidation),
                        ),
                      if (adminCanSection(profile, 'payouts'))
                        _ActionTile(
                          label: 'VERSEMENTS GAINS',
                          icon: Icons.savings,
                          color: ArenaColors.tierGoldWarm,
                          onTap: () => context.push(AdminRoutes.superPayouts),
                        ),
                      _ActionTile(
                        label: 'COLLECTEURS',
                        icon: Icons.account_balance_wallet,
                        onTap: () => context.push(AdminRoutes.superCollectors),
                      ),
                      _ActionTile(
                        label: 'JEUX',
                        icon: Icons.videogame_asset,
                        onTap: () => context.push(AdminRoutes.superGames),
                      ),
                      _ActionTile(
                        label: 'COMPÉTITIONS GRATUITES',
                        icon: Icons.card_giftcard,
                        color: ArenaColors.statusOk,
                        onTap: () =>
                            context.push(AdminRoutes.superFreeCredits),
                      ),
                      _ActionTile(
                        label: 'GROUPE WHATSAPP',
                        icon: Icons.forum,
                        color: ArenaColors.statusOk,
                        onTap: () => context.push(AdminRoutes.superWhatsAppGroup),
                      ),
                      if (adminCanSection(profile, 'revenue'))
                        _ActionTile(
                          label: 'REVENUE PLATEFORME',
                          icon: Icons.bar_chart,
                          color: ArenaColors.tierGoldWarm,
                          onTap: () => context.push(AdminRoutes.superRevenue),
                        ),
                      if (adminCanSection(profile, 'promo'))
                        _ActionTile(
                          label: 'ESPACE PUBLICITAIRE',
                          icon: Icons.image,
                          onTap: () => context.push(AdminRoutes.superPromoBanner),
                        ),
                      if (adminCanSection(profile, 'tutorial'))
                        _ActionTile(
                          label: 'VIDÉO TUTORIEL',
                          icon: Icons.play_circle,
                          color: accent,
                          onTap: () => context.push(AdminRoutes.superTutorialVideo),
                        ),
                      if (adminCanSection(profile, 'tutorial'))
                        _ActionTile(
                          label: 'RÈGLES PAR JEU',
                          icon: Icons.menu_book,
                          onTap: () => context.push(AdminRoutes.superGameRules),
                        ),
                      if (adminCanSection(profile, 'anticheat'))
                        _ActionTile(
                          label: 'ANTI-TRICHE',
                          icon: Icons.shield,
                          color: accent,
                          onTap: () => context.push(AdminRoutes.superAntiCheat),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: ArenaSpacing.lg),
                ArenaSectionTitle('📜 ACTIVITÉ RÉCENTE', color: accent),
                const SizedBox(height: ArenaSpacing.sm),
                _RecentActivity(entries: recent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.kpis});
  final AsyncValue<AdminKpis> kpis;

  @override
  Widget build(BuildContext context) {
    final activeComps = kpis.maybeWhen(
      data: (k) => k.activeCompetitions.toString(),
      orElse: () => '—',
    );
    final liveMatches = kpis.maybeWhen(
      data: (k) => k.liveMatches.toString(),
      orElse: () => '—',
    );
    final disputes = kpis.maybeWhen(
      data: (k) => k.openDisputes.toString(),
      orElse: () => '—',
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: _KpiTile(
              value: disputes,
              label: 'Disputes',
              color: ArenaColors.neonRed,
              big: true,
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _KpiTile(
                  value: liveMatches,
                  label: 'Matchs en cours',
                  color: ArenaColors.statusWarn,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                _KpiTile(
                  value: activeComps,
                  label: 'Compét. actives',
                  color: ArenaColors.signalBlue,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.value,
    required this.label,
    required this.color,
    this.big = false,
  });

  final String value;
  final String label;
  final Color color;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final number = ArenaChromeText(
      value,
      style: big
          ? ArenaText.display.copyWith(fontSize: 104)
          : ArenaText.bigNumber,
      color: big ? null : color,
      fit: true,
    );
    return ArenaSurface(
      accent: color,
      padding: EdgeInsets.all(big ? ArenaSpacing.lg : ArenaSpacing.md),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            number,
            const SizedBox(height: 2),
            Text(
              label,
              style: big
                  ? ArenaText.section
                  : ArenaText.body,
            ),
          ],
        ),
      ),
    );
  }
}

class _PayoutsKpi extends StatelessWidget {
  const _PayoutsKpi({required this.kpis});
  final AsyncValue<AdminKpis> kpis;

  @override
  Widget build(BuildContext context) {
    final count = kpis.maybeWhen(
      data: (k) => k.pendingPayouts.toString(),
      orElse: () => '—',
    );
    final amount = kpis.maybeWhen(
      data: (k) => NumberFormat('#,###', 'fr_FR')
          .format(k.pendingPayoutsAmountLocal.round())
          .replaceAll(',', ' '),
      orElse: () => '—',
    );

    const gold = ArenaColors.tierGoldWarm;
    return ArenaSurface(
      accent: gold,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Payouts en attente', style: ArenaText.body),
                const SizedBox(height: ArenaSpacing.xs),
                ArenaBigValue(amount, color: gold, unit: 'XAF', size: 54),
              ],
            ),
          ),
          const SizedBox(width: ArenaSpacing.md),
          Column(
            children: [
              const ArenaIconTile(icon: Icons.savings, color: gold),
              const SizedBox(height: ArenaSpacing.xs),
              Text(count, style: ArenaText.bigNumber.copyWith(color: gold)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Raccourcis en tuiles : trois par ligne, deux si le texte est agrandi ou
/// l'écran étroit.
class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final perRow = box.maxWidth / scale < 300 ? 2 : 3;
          const gap = ArenaSpacing.sm;
          final width = (box.maxWidth - gap * (perRow - 1)) / perRow;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final c in children)
                SizedBox(width: width.floorToDouble(), child: c),
            ],
          );
        },
      );
}

/// Coupe le libellé à son dernier espace (deux lignes dans la tuile).
String _twoLines(String label) {
  final i = label.lastIndexOf(' ');
  return i < 0 ? label : label.replaceRange(i, i + 1, '\n');
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.label,
    required this.icon,
    required this.onTap,
    this.color,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? ArenaColors.signalBlue;
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      button: true,
      child: ArenaSurface(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Container(
          height: 64 + scaler.scale(40),
          width: double.infinity,
          padding: const EdgeInsets.all(ArenaSpacing.sm),
          decoration: BoxDecoration(
            gradient: ArenaUltra.tint(c),
            borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
            border: Border.all(color: c.withValues(alpha: 0.45)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: c, size: 30),
              const SizedBox(height: ArenaSpacing.sm),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _twoLines(label),
                    textAlign: TextAlign.center,
                    style: ArenaText.section.copyWith(fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertCards extends StatelessWidget {
  const _AlertCards({required this.kpis});
  final AsyncValue<AdminKpis> kpis;

  @override
  Widget build(BuildContext context) {
    final disputes = kpis.maybeWhen(
      data: (k) => k.openDisputes,
      orElse: () => 0,
    );
    final pendingPayouts = kpis.maybeWhen(
      data: (k) => k.pendingPayouts,
      orElse: () => 0,
    );

    if (disputes == 0 && pendingPayouts == 0) {
      return const ArenaNotice(
        color: ArenaColors.statusOk,
        message: '✅ Aucune alerte — bonne journée.',
      );
    }

    return Column(
      children: [
        if (disputes > 0)
          _AlertCard(
            icon: Icons.gavel,
            title:
                '$disputes ${disputes == 1 ? 'dispute ouverte' : 'disputes ouvertes'}',
            subtitle: "À traiter dans l'onglet Matchs",
            accent: ArenaColors.neonRed,
          ),
        if (disputes > 0 && pendingPayouts > 0)
          const SizedBox(height: ArenaSpacing.sm),
        if (pendingPayouts > 0)
          _AlertCard(
            icon: Icons.timer_outlined,
            title: 'Payouts en attente de validation',
            subtitle:
                '$pendingPayouts ${pendingPayouts == 1 ? 'joueur concerné' : 'joueurs concernés'}',
            accent: ArenaColors.statusWarn,
          ),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;

  @override
  Widget build(BuildContext context) => ArenaNotice(
        color: accent,
        icon: icon,
        title: title,
        message: subtitle,
      );
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({required this.entries});
  final AsyncValue<List<AdminAuditLog>> entries;

  @override
  Widget build(BuildContext context) {
    return entries.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(ArenaSpacing.md),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(ArenaSpacing.md),
        child: Text('Erreur de chargement : $e', style: ArenaText.bodyMuted),
      ),
      data: (list) {
        final recent = list.take(5).toList(growable: false);
        if (recent.isEmpty) {
          return Text(
            'Aucune action récente.',
            style: ArenaText.bodyMuted,
          );
        }
        return Column(
          children: [
            for (var i = 0; i < recent.length; i++) ...[
              _ActivityRow(
                entry: recent[i],
                isLast: i == recent.length - 1,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Étape de la frise d'activité : pastille reliée à la suivante.
class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.entry, required this.isLast});
  final AdminAuditLog entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final visual = _visualFor(entry.action);
    return Stack(
      children: [
        if (!isLast)
          const Positioned(
            left: 18,
            top: 38,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: ArenaColors.borderHi),
          ),
        Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : ArenaSpacing.lg),
          child: Row(
            children: [
              ArenaAvatar(initials: visual.emoji, color: visual.color),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(visual.label, style: ArenaText.h3),
                    const SizedBox(height: 2),
                    Text(
                      _formatTimestamp(entry.createdAt),
                      style: ArenaText.bodyMuted,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActivityVisual {
  const _ActivityVisual({
    required this.emoji,
    required this.color,
    required this.label,
  });
  final String emoji;
  final ArenaAvatarColor color;
  final String label;
}

_ActivityVisual _visualFor(String action) {
  switch (action) {
    case 'payout_validated':
      return const _ActivityVisual(
        emoji: '💰',
        color: ArenaAvatarColor.green,
        label: 'Payout validé',
      );
    case 'payout_refused':
      return const _ActivityVisual(
        emoji: '🚫',
        color: ArenaAvatarColor.red,
        label: 'Payout refusé',
      );
    case 'dispute_resolved':
      return const _ActivityVisual(
        emoji: '⚖',
        color: ArenaAvatarColor.orange,
        label: 'Dispute tranchée',
      );
    case 'user_banned':
      return const _ActivityVisual(
        emoji: '🚫',
        color: ArenaAvatarColor.red,
        label: 'Utilisateur banni',
      );
    case 'user_unbanned':
      return const _ActivityVisual(
        emoji: '✅',
        color: ArenaAvatarColor.green,
        label: 'Utilisateur réactivé',
      );
    case 'match_verdict':
      return const _ActivityVisual(
        emoji: '⚽',
        color: ArenaAvatarColor.blue,
        label: 'Score validé',
      );
    case 'bracket_generated':
      return const _ActivityVisual(
        emoji: '🏆',
        color: ArenaAvatarColor.orange,
        label: 'Bracket généré',
      );
    case 'competition_created':
      return const _ActivityVisual(
        emoji: '➕',
        color: ArenaAvatarColor.cyan,
        label: 'Compétition créée',
      );
    case 'competition_cancelled':
      return const _ActivityVisual(
        emoji: '🚫',
        color: ArenaAvatarColor.red,
        label: 'Compétition annulée',
      );
    default:
      return _ActivityVisual(
        emoji: '•',
        color: ArenaAvatarColor.blue,
        label: action.replaceAll('_', ' '),
      );
  }
}

String _formatTimestamp(DateTime? at) {
  if (at == null) return '';
  final diff = DateTime.now().difference(at);
  if (diff.inMinutes < 1) return "À l'instant";
  if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
  if (diff.inDays == 1) return 'Hier';
  if (diff.inDays < 7) return '${diff.inDays}j';
  return DateFormat('dd/MM HH:mm').format(at);
}
