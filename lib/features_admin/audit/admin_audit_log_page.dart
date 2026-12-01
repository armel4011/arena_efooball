import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/admin_audit_log.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · A15 — admin audit log.
///
/// Searches `admin_audit_log` via [adminAuditLogProvider]. Category +
/// period chips translate to repository filters. Each row renders the
/// action type, target reference, and timestamp.
///
/// Maps to screen A15 of `arena_v2.html`.
class AdminAuditLogPage extends ConsumerStatefulWidget {
  const AdminAuditLogPage({super.key});

  @override
  ConsumerState<AdminAuditLogPage> createState() => _AdminAuditLogPageState();
}

class _AdminAuditLogPageState extends ConsumerState<AdminAuditLogPage> {
  final _searchCtrl = TextEditingController();
  String? _category;
  int? _periodDays = 7;
  String _searchQuery = '';

  static const _categories = <(String?, String)>[
    (null, 'Toutes'),
    ('payout', 'Payouts'),
    ('dispute', 'Disputes'),
    ('ban', 'Bans'),
    ('stream', 'Streams'),
  ];

  static const _periods = <(int?, String)>[
    (1, "Aujourd'hui"),
    (7, '7 jours'),
    (30, '30 jours'),
    (null, 'Tout'),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(
      adminAuditLogProvider(
        AdminAuditLogFilter(
          category: _category,
          periodDays: _periodDays,
          searchQuery: _searchQuery.isEmpty ? null : _searchQuery,
        ),
      ),
    );

    return Scaffold(
      appBar: const ArenaAppBar(title: "Journal d'audit"),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              ArenaTextField(
                controller: _searchCtrl,
                hint: '🔍 Rechercher action, admin, ressource…',
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
              ),
              const SizedBox(height: ArenaSpacing.md),
              _ChipsRow(
                labels: [for (final (_, l) in _categories) l],
                color: Theme.of(context).colorScheme.primary,
                currentIndex: _categories.indexWhere((e) => e.$1 == _category),
                onTap: (i) => setState(() => _category = _categories[i].$1),
              ),
              const SizedBox(height: ArenaSpacing.xs),
              _ChipsRow(
                labels: [for (final (_, l) in _periods) l],
                color: ArenaColors.signalBlue,
                currentIndex: _periods.indexWhere((e) => e.$1 == _periodDays),
                onTap: (i) => setState(() => _periodDays = _periods[i].$1),
              ),
              const SizedBox(height: ArenaSpacing.md),
              entries.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(ArenaSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(ArenaSpacing.md),
                  child: Text(
                    'Erreur de chargement : $e',
                    style: ArenaText.bodyMuted,
                  ),
                ),
                data: (rows) => rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(ArenaSpacing.lg),
                        child: Text(
                          'Aucune entrée pour ce filtre.',
                          style: ArenaText.bodyMuted,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < rows.length; i++)
                            _LogCard(
                              entry: rows[i],
                              isLast: i == rows.length - 1,
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipsRow extends StatelessWidget {
  const _ChipsRow({
    required this.labels,
    required this.currentIndex,
    required this.onTap,
    required this.color,
  });

  final List<String> labels;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: ArenaSpacing.sm),
              child: Semantics(
                button: true,
                selected: i == currentIndex,
                child: InkWell(
                  onTap: () => onTap(i),
                  borderRadius: BorderRadius.circular(ArenaRadius.round),
                  child: AnimatedContainer(
                    duration: ArenaDurations.short,
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: ArenaSpacing.lg,
                      vertical: ArenaSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      gradient: i == currentIndex
                          ? ArenaUltra.button(color)
                          : ArenaUltra.glass,
                      borderRadius: BorderRadius.circular(ArenaRadius.round),
                      border: Border.all(color: ArenaColors.borderHi),
                    ),
                    child: Align(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(
                        labels[i],
                        style: i == currentIndex
                            ? ArenaText.h3
                            : ArenaText.body,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Entrée du journal : pastille sur la frise, fiche à droite.
class _LogCard extends StatelessWidget {
  const _LogCard({required this.entry, required this.isLast});
  final AdminAuditLog entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final visual = _visualFor(entry.action);
    final justification =
        entry.afterState['justification'] ?? entry.beforeState['justification'];
    final quote = (justification is String && justification.isNotEmpty)
        ? '"$justification"'
        : null;

    return Stack(
      children: [
        if (!isLast)
          const Positioned(
            left: 20,
            top: ArenaSpacing.lg,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: ArenaColors.borderHi),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: ArenaSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: ArenaSpacing.md),
                child: ArenaIconTile(
                  icon: _iconFor(entry.action),
                  color: visual.color,
                  size: 42,
                ),
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: ArenaSurface(
                  accent: visual.color,
                  padding: const EdgeInsets.all(ArenaSpacing.md),
                  child: _details(visual, quote),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _details(_ActionVisual visual, String? quote) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  visual.headerWith(entry.action),
                  style: ArenaText.section,
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Text(_formatTime(entry.createdAt), style: ArenaText.monoSmall),
            ],
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Text(
            '${_shortId(entry.adminId)} · ${visual.actionVerb} ',
            style: ArenaText.h3,
          ),
          if (entry.targetType != null && entry.targetId != null)
            Text(
              '${entry.targetType}#${_shortId(entry.targetId!)}',
              style: ArenaText.mono,
            ),
          if (quote != null) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              quote,
              style: ArenaText.body.copyWith(fontStyle: FontStyle.italic),
            ),
          ],
          if (entry.ipAddress != null) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              'IP ${entry.ipAddress}'
              '${entry.userAgent != null ? ' · ${entry.userAgent}' : ''}',
              style: ArenaText.monoSmall,
              textAlign: TextAlign.end,
            ),
          ],
        ],
      );

  static IconData _iconFor(String action) => switch (action) {
        'payout_validated' => Icons.payments,
        'payout_refused' ||
        'user_banned' ||
        'competition_cancelled' =>
          Icons.block,
        'dispute_resolved' || 'dispute_cancelled' => Icons.gavel,
        'user_unbanned' => Icons.check,
        'stream_enabled' ||
        'stream_disabled' ||
        'stream_cut' =>
          Icons.live_tv,
        'match_verdict' => Icons.sports_soccer,
        'bracket_generated' => Icons.emoji_events,
        'competition_created' => Icons.add,
        _ => Icons.history,
      };

  static String _shortId(String id) => id.length < 8 ? id : id.substring(0, 8);

  static String _formatTime(DateTime? at) {
    if (at == null) return '';
    final now = DateTime.now();
    if (now.year == at.year && now.month == at.month && now.day == at.day) {
      return DateFormat('HH:mm').format(at);
    }
    return DateFormat('dd/MM HH:mm').format(at);
  }
}

class _ActionVisual {
  const _ActionVisual({
    required this.emoji,
    required this.label,
    required this.color,
    required this.actionVerb,
  });

  final String emoji;
  final String label;
  final Color color;
  final String actionVerb;

  String headerWith(String action) {
    if (label.isNotEmpty) return '$emoji $label';
    return '$emoji ${action.replaceAll('_', ' ')}';
  }
}

_ActionVisual _visualFor(String action) {
  switch (action) {
    case 'payout_validated':
      return const _ActionVisual(
        emoji: '💰',
        label: 'Payout validé',
        color: ArenaColors.statusOk,
        actionVerb: 'a validé',
      );
    case 'payout_refused':
      return const _ActionVisual(
        emoji: '🚫',
        label: 'Payout refusé',
        color: ArenaColors.neonRed,
        actionVerb: 'a refusé',
      );
    case 'dispute_resolved':
      return const _ActionVisual(
        emoji: '⚖',
        label: 'Dispute tranchée',
        color: ArenaColors.statusWarn,
        actionVerb: 'a tranché',
      );
    case 'dispute_cancelled':
      return const _ActionVisual(
        emoji: '⚖',
        label: 'Dispute annulée',
        color: ArenaColors.statusWarn,
        actionVerb: 'a annulé',
      );
    case 'user_banned':
      return const _ActionVisual(
        emoji: '🚫',
        label: 'User banni',
        color: ArenaColors.neonRed,
        actionVerb: 'a banni',
      );
    case 'user_unbanned':
      return const _ActionVisual(
        emoji: '✅',
        label: 'User réactivé',
        color: ArenaColors.statusOk,
        actionVerb: 'a réactivé',
      );
    case 'stream_enabled':
    case 'stream_disabled':
    case 'stream_cut':
      return const _ActionVisual(
        emoji: '📺',
        label: 'Stream',
        color: ArenaColors.signalBlue,
        actionVerb: 'a modifié',
      );
    case 'match_verdict':
      return const _ActionVisual(
        emoji: '⚽',
        label: 'Verdict match',
        color: ArenaColors.signalBlue,
        actionVerb: 'a validé',
      );
    case 'bracket_generated':
      return const _ActionVisual(
        emoji: '🏆',
        label: 'Bracket généré',
        color: ArenaColors.signalBlue,
        actionVerb: 'a généré',
      );
    case 'competition_created':
      return const _ActionVisual(
        emoji: '➕',
        label: 'Compétition créée',
        color: ArenaColors.signalBlue,
        actionVerb: 'a créé',
      );
    case 'competition_cancelled':
      return const _ActionVisual(
        emoji: '🚫',
        label: 'Compétition annulée',
        color: ArenaColors.neonRed,
        actionVerb: 'a annulé',
      );
    default:
      return const _ActionVisual(
        emoji: '•',
        label: '',
        color: ArenaColors.silver,
        actionVerb: 'a effectué',
      );
  }
}
