import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_kpis_repository.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_stats.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Dashboard admin desktop — KPIs en grille, actions rapides et fil
/// d'activité récent, sur une mise en page multi-colonnes.
///
/// Réutilise [adminKpisProvider] et [adminAuditLogProvider] (les mêmes
/// providers que le dashboard mobile).
class DesktopDashboardPage extends ConsumerWidget {
  const DesktopDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kpisAsync = ref.watch(adminKpisProvider);
    final auditAsync = ref.watch(
      adminAuditLogProvider(const AdminAuditLogFilter(periodDays: 7)),
    );

    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: DesktopPageTitle(
        'TABLEAU DE BORD',
        padding: kDesktopPageInsets,
        actions: [
          DesktopIconAction(
            icon: FluentIcons.refresh,
            tooltip: 'Actualiser',
            onPressed: () {
              ref
                ..invalidate(adminKpisProvider)
                ..invalidate(adminAuditLogProvider)
                ..invalidate(freeRewardCreditStatsProvider);
            },
          ),
          DesktopCta(
            label: 'Nouvelle compétition',
            icon: FluentIcons.add,
            onPressed: () => context.go(AdminDesktopRoutes.competitionsCreate),
          ),
        ],
      ),
      content: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: ArenaDesktop.pagePadding,
        ),
        children: [
          // ─── KPIs ────────────────────────────────────────────────
          kpisAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: ProgressRing()),
            ),
            error: (e, _) => InfoBar(
              title: const Text('Impossible de charger les KPIs'),
              content: Text('$e'),
              severity: InfoBarSeverity.error,
            ),
            data: (kpis) => SizedBox(
              height: 248,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 38,
                    child: _KpiCard(
                      icon: FluentIcons.warning,
                      label: 'Litiges ouverts',
                      value: '${kpis.openDisputes}',
                      accent: ArenaColors.neonRed,
                      hero: true,
                      onTap: () => context.go(AdminDesktopRoutes.matches),
                    ),
                  ),
                  const SizedBox(width: ArenaDesktop.cardGap),
                  Expanded(
                    flex: 62,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _KpiCard(
                                  icon: FluentIcons.game,
                                  label: 'Matchs en cours',
                                  value: '${kpis.liveMatches}',
                                  accent: ArenaColors.statusWarn,
                                  onTap: () =>
                                      context.go(AdminDesktopRoutes.matches),
                                ),
                              ),
                              const SizedBox(width: ArenaDesktop.cardGap),
                              Expanded(
                                child: _KpiCard(
                                  icon: FluentIcons.trophy2,
                                  label: 'Compétitions actives',
                                  value: '${kpis.activeCompetitions}',
                                  accent: ArenaColors.signalBlue,
                                  onTap: () => context
                                      .go(AdminDesktopRoutes.competitions),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: ArenaDesktop.cardGap),
                        Expanded(
                          child: _KpiCard(
                            icon: FluentIcons.money,
                            label: 'Paiements en attente',
                            value: '${kpis.pendingPayouts}',
                            sublabel: NumberFormat.compact(locale: 'fr')
                                .format(kpis.pendingPayoutsAmountLocal),
                            accent: ArenaColors.tierGoldWarm,
                            onTap: () => context.go(AdminDesktopRoutes.payouts),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),

          // ─── Compétitions gratuites (pays de l'admin) ────────────
          // Carte masquée si les statistiques sont indisponibles. Le clic
          // (réglages) est réservé au super-admin.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: FreeCreditsStatsCard(
              onTap: (ref.watch(currentProfileProvider).valueOrNull
                          ?.isSuperAdmin ??
                      false)
                  ? () => context.go(AdminDesktopRoutes.superFreeCredits)
                  : null,
            ),
          ),
          const SizedBox(height: 32),

          // ─── Activité récente ────────────────────────────────────
          const ArenaSectionTitle(
            'ACTIVITÉ RÉCENTE (7 JOURS)',
            color: ArenaColors.neonRed,
          ),
          const SizedBox(height: 12),
          auditAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: ProgressRing()),
            ),
            error: (e, _) => InfoBar(
              title: const Text("Impossible de charger l'activité"),
              content: Text('$e'),
              severity: InfoBarSeverity.error,
            ),
            data: (entries) {
              if (entries.isEmpty) {
                return const DesktopUltraCard(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text('Aucune action admin sur les 7 derniers '
                        'jours.'),
                  ),
                );
              }
              return DesktopTable(
                columns: _auditColumns,
                rows: [
                  for (final entry in entries.take(10))
                    _AuditRow(
                      action: entry.action,
                      targetType: entry.targetType,
                      createdAt: entry.createdAt,
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Widgets privés
// ─────────────────────────────────────────────────────────────────────

const List<DesktopColumn> _auditColumns = [
  DesktopColumn('ACTION', flex: 5),
  DesktopColumn('CIBLE', flex: 3),
  DesktopColumn('HORODATAGE', flex: 2),
];

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    required this.onTap,
    this.sublabel,
    this.hero = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? sublabel;
  final Color accent;
  final VoidCallback onTap;

  /// Grande tuile : chiffre géant chromé.
  final bool hero;

  @override
  Widget build(BuildContext context) {
    return HoverButton(
      onPressed: onTap,
      builder: (context, states) {
        return FocusBorder(
          focused: states.isFocused,
          child: DesktopUltraCard(
            accent: accent,
            glow: states.isHovered || states.isPressed,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: ArenaText.body.copyWith(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(icon, size: hero ? 24 : 20, color: accent),
                  ],
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ArenaBigValue(
                      value,
                      size: hero ? 180 : 58,
                      color: hero ? null : accent,
                      unit: sublabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({
    required this.action,
    this.targetType,
    this.createdAt,
  });

  final String action;
  final String? targetType;
  final DateTime? createdAt;

  @override
  Widget build(BuildContext context) {
    final timestamp = createdAt;
    return DesktopTableRow(
      columns: _auditColumns,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      cells: [
        Row(
          children: [
            const ArenaIconTile(icon: FluentIcons.history, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                action,
                style: ArenaText.h3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        Text(
          targetType ?? '',
          style: ArenaText.bodyMuted.copyWith(fontSize: 13),
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          timestamp == null
              ? ''
              : DateFormat('dd MMM HH:mm', 'fr').format(timestamp.toLocal()),
          style: ArenaText.mono,
        ),
      ],
    );
  }
}
