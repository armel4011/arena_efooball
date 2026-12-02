import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_users_repository.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/auth_admin/widgets/totp_gate.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits.dart';
import 'package:arena/features_admin/super_admin/super_admin_ultra.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/whatsapp_export.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_card.dart';
import 'package:arena/features_shared/widgets/arena_filter_menu.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// PHASE 11 · SA3 — super-admin user management.
///
/// Lot C : tous les filtres scattered (status, pays, activité, coupable,
/// compétition) sont consolidés dans un seul `ArenaFilterMenu` déroulant
/// + une SearchField. Le filtre par compétition (item 2) liste les
/// compétitions actives via `filterableCompetitionsProvider`.
class SuperAdminUsers extends ConsumerStatefulWidget {
  const SuperAdminUsers({super.key});

  @override
  ConsumerState<SuperAdminUsers> createState() => _SuperAdminUsersState();
}

class _SuperAdminUsersState extends ConsumerState<SuperAdminUsers> {
  final _searchCtrl = TextEditingController();
  AdminUsersFilter _filter = const AdminUsersFilter();
  bool _exporting = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Exporte en CSV les numéros WhatsApp des utilisateurs correspondant aux
  /// filtres actuellement appliqués (pays, statut, activité, compétition…).
  /// Limite élevée pour récupérer TOUT le sous-ensemble filtré, pas seulement
  /// la page affichée.
  Future<void> _exportWhatsapp() async {
    final scaffold = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final users = await ref.read(adminUsersRepositoryProvider).list(
            filter: _filter,
            limit: 100000,
          );
      final credits = await ref
          .read(freeRewardCreditsRepositoryProvider)
          .fetchBalances(users.map((u) => u.id));
      final bytes = buildWhatsappCsvBytes(users, freeCredits: credits);
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Exporter les numéros WhatsApp',
        fileName: 'arena-whatsapp.csv',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
      if (!mounted) return;
      if (savedPath == null) {
        scaffold.showSnackBar(
          const SnackBar(content: Text('Export annulé.')),
        );
        return;
      }
      scaffold.showSnackBar(
        SnackBar(
          content: Text('${users.length} numéros exportés : $savedPath'),
          backgroundColor: ArenaColors.statusOk,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (mounted) {
        scaffold.showSnackBar(
          SnackBar(content: Text('Export WhatsApp échoué : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(adminUsersProvider(_filter));
    final compsAsync = ref.watch(filterableCompetitionsProvider);

    return Scaffold(
      appBar: const ArenaAppBar(title: 'UTILISATEURS'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ActionTile(
                      label: 'Requêtes',
                      icon: Icons.mark_email_unread_outlined,
                      tooltip: 'Arena Requête',
                      onTap: () => context.go(AdminRoutes.superReintegration),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionTile(
                      label: 'Support',
                      icon: Icons.support_agent_outlined,
                      tooltip: 'Support',
                      onTap: () => context.go(AdminRoutes.superSupport),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionTile(
                      label: 'MAJ app',
                      icon: Icons.system_update_alt,
                      tooltip: 'Mise à jour app',
                      onTap: () => context.go(AdminRoutes.superAppUpdate),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionTile(
                      label: 'Notif',
                      icon: Icons.campaign_outlined,
                      tooltip: 'Notif broadcast',
                      onTap: () => context.go(AdminRoutes.superBroadcast),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionTile(
                      label: 'CSV',
                      icon: Icons.download_outlined,
                      tooltip: 'Exporter les numéros WhatsApp (CSV)',
                      onTap: _exporting ? null : _exportWhatsapp,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ArenaSpacing.md),
              ArenaTextField(
                controller: _searchCtrl,
                hint: '🔍 Rechercher username, email…',
                onChanged: (v) => setState(() {
                  final q = v.trim();
                  _filter = _filter.copyWith(
                    searchQuery: q.isEmpty ? null : q,
                    resetSearch: q.isEmpty,
                  );
                }),
              ),
              const SizedBox(height: ArenaSpacing.md),
              // ─── Filter menu déroulant (item 1 + 2) ────────────────
              Row(
                children: [
                  compsAsync.when(
                    data: (comps) => ArenaFilterMenu(
                      activeCount: _activeFilterCount(),
                      sections: _buildSections(comps),
                      initialSelection: _selectionFromFilter(),
                      onApply: _applySelection,
                    ),
                    loading: () => const _LoadingFilterButton(),
                    error: (_, __) => ArenaFilterMenu(
                      activeCount: _activeFilterCount(),
                      sections: _buildSections(const []),
                      initialSelection: _selectionFromFilter(),
                      onApply: _applySelection,
                    ),
                  ),
                  const Spacer(),
                  if (_filter.hasAdvancedFilter ||
                      _filter.countryCode != null ||
                      _filter.filter != null)
                    TextButton(
                      onPressed: _resetAll,
                      child: Text(
                        'Réinitialiser',
                        style: ArenaText.h3,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: ArenaSpacing.sm),
              // Badges compétitions actives (item 2/C.2 — multi)
              if (_filter.competitionIds.isNotEmpty)
                _ActiveCompetitionsBadges(
                  competitionIds: _filter.competitionIds,
                  comps: compsAsync.asData?.value ?? const [],
                  onClearOne: (id) => setState(() {
                    final remaining =
                        _filter.competitionIds.where((c) => c != id).toList();
                    _filter = _filter.copyWith(
                      competitionIds: remaining,
                      resetCompetitionIds: remaining.isEmpty,
                    );
                  }),
                ),
              const SizedBox(height: ArenaSpacing.md),
              users.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Text('Erreur : $e', style: ArenaText.bodyMuted),
                data: (list) => list.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(ArenaSpacing.md),
                        child: Text(
                          'Aucun utilisateur pour ces filtres.',
                          style: ArenaText.bodyMuted,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : Column(
                        children: [
                          for (final u in list) ...[
                            _UserCard(profile: u),
                            const SizedBox(height: ArenaSpacing.md),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Filter helpers (mapping AdminUsersFilter ↔ ArenaFilterMenu) ───

  /// Build the filter sections — status, pays, activité, coupable,
  /// compétition. La liste compétitions est dynamique (passée en param).
  List<ArenaFilterSection> _buildSections(
    List<FilterableCompetition> comps,
  ) {
    return [
      const ArenaFilterSection(
        id: 'status',
        title: 'Statut',
        mode: ArenaFilterMode.radio,
        options: [
          ArenaFilterOption(id: 'active', label: 'Actifs'),
          ArenaFilterOption(id: 'banned', label: 'Bannis'),
          ArenaFilterOption(id: 'kyc_pending', label: 'KYC pending'),
        ],
      ),
      const ArenaFilterSection(
        id: 'country',
        title: 'Pays',
        mode: ArenaFilterMode.radio,
        options: [
          ArenaFilterOption(id: 'CM', label: '🇨🇲 Cameroun'),
          ArenaFilterOption(id: 'SN', label: '🇸🇳 Sénégal'),
          ArenaFilterOption(id: 'CI', label: "🇨🇮 Côte d'Ivoire"),
          ArenaFilterOption(id: 'BF', label: '🇧🇫 Burkina Faso'),
        ],
      ),
      const ArenaFilterSection(
        id: 'activity',
        title: 'Activité',
        options: [
          ArenaFilterOption(id: 'won', label: '🏆 A gagné'),
          ArenaFilterOption(id: 'paid', label: '💳 A payé'),
          ArenaFilterOption(id: 'rewarded', label: '💰 A reçu un gain'),
          ArenaFilterOption(id: 'disputed', label: '⚖ Litige'),
        ],
      ),
      const ArenaFilterSection(
        id: 'guilty',
        title: '3-strikes (verdicts coupables)',
        mode: ArenaFilterMode.radio,
        options: [
          ArenaFilterOption(id: '1', label: '🚨 ≥ 1'),
          ArenaFilterOption(id: '2', label: '🚨🚨 ≥ 2'),
          ArenaFilterOption(id: '3', label: '⛔ ≥ 3 (banni à vie)'),
        ],
      ),
      ArenaFilterSection(
        id: 'competition',
        title: 'Compétitions (multi-sélection)',
        options: [
          for (final c in comps)
            ArenaFilterOption(
              id: c.id,
              label: '${c.name} · ${c.currentPlayers}/${c.maxPlayers}',
            ),
        ],
      ),
      ArenaFilterSection(
        id: 'games',
        title: "Jeux d'intérêt (sondage · multi-sélection)",
        options: [
          for (final g in GameType.values)
            ArenaFilterOption(id: g.value, label: g.label),
        ],
      ),
    ];
  }

  Map<String, List<String>> _selectionFromFilter() {
    return {
      'status': [if (_filter.filter != null) _filter.filter!],
      'country': [if (_filter.countryCode != null) _filter.countryCode!],
      'activity': [
        if (_filter.wonCompetition) 'won',
        if (_filter.paidEntry) 'paid',
        if (_filter.receivedReward) 'rewarded',
        if (_filter.hadDispute) 'disputed',
      ],
      'guilty': [
        if (_filter.guiltyMinCount != null) '${_filter.guiltyMinCount}',
      ],
      'competition': _filter.competitionIds,
      'games': [for (final g in _filter.games) g.value],
    };
  }

  void _applySelection(Map<String, List<String>> selection) {
    setState(() {
      final status = selection['status']?.firstOrNull;
      final country = selection['country']?.firstOrNull;
      final activity = selection['activity'] ?? const <String>[];
      final guiltyStr = selection['guilty']?.firstOrNull;
      final competitions = selection['competition'] ?? const <String>[];
      final games = [
        for (final v in selection['games'] ?? const <String>[])
          GameType.fromValue(v),
      ];

      _filter = _filter.copyWith(
        filter: status,
        resetFilter: status == null,
        countryCode: country,
        resetCountryCode: country == null,
        wonCompetition: activity.contains('won'),
        paidEntry: activity.contains('paid'),
        receivedReward: activity.contains('rewarded'),
        hadDispute: activity.contains('disputed'),
        guiltyMinCount: guiltyStr == null ? null : int.parse(guiltyStr),
        resetGuiltyMin: guiltyStr == null,
        competitionIds: competitions,
        resetCompetitionIds: competitions.isEmpty,
        games: games,
        resetGames: games.isEmpty,
      );
    });
  }

  int _activeFilterCount() {
    var n = 0;
    if (_filter.filter != null) n++;
    if (_filter.countryCode != null) n++;
    if (_filter.wonCompetition) n++;
    if (_filter.paidEntry) n++;
    if (_filter.receivedReward) n++;
    if (_filter.hadDispute) n++;
    if (_filter.guiltyMinCount != null) n++;
    if (_filter.competitionIds.isNotEmpty) n++;
    if (_filter.games.isNotEmpty) n++;
    return n;
  }

  void _resetAll() {
    setState(() {
      final keepSearch = _filter.searchQuery;
      _filter = AdminUsersFilter(searchQuery: keepSearch);
    });
  }
}

/// Raccourci vers un outil (icône + libellé court).
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.label,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = onTap == null ? ArenaColors.silverDim : ArenaColors.bone;
    return Tooltip(
      message: tooltip,
      child: ArenaSurface(
        radius: ArenaRadius.lg,
        padding: const EdgeInsets.symmetric(
          horizontal: ArenaSpacing.xs,
          vertical: ArenaSpacing.md,
        ),
        onTap: onTap,
        child: Center(
          heightFactor: 1,
          child: Column(
            children: [
              Icon(icon, color: c, size: 24),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: ArenaText.body.copyWith(color: c)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingFilterButton extends StatelessWidget {
  const _LoadingFilterButton();

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      radius: ArenaRadius.xl,
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.md,
        vertical: 10,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 6),
          Text('Chargement…', style: ArenaText.body),
        ],
      ),
    );
  }
}

class _ActiveCompetitionsBadges extends StatelessWidget {
  const _ActiveCompetitionsBadges({
    required this.competitionIds,
    required this.comps,
    required this.onClearOne,
  });

  final List<String> competitionIds;
  final List<FilterableCompetition> comps;
  final ValueChanged<String> onClearOne;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.xs,
      runSpacing: ArenaSpacing.xs,
      children: [
        for (final id in competitionIds)
          _buildChip(id, comps.where((c) => c.id == id).firstOrNull),
      ],
    );
  }

  Widget _buildChip(String id, FilterableCompetition? c) {
    final label = c == null ? '🏆 Compétition ciblée' : '🏆 ${c.name}';
    return Container(
      padding: const EdgeInsets.only(left: ArenaSpacing.md),
      decoration: BoxDecoration(
        gradient: ArenaUltra.tint(ArenaColors.signalBlue),
        borderRadius: ArenaRadius.pill,
        border: Border.all(color: ArenaColors.signalBlue),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: ArenaText.h3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          InkResponse(
            onTap: () => onClearOne(id),
            radius: 22,
            child: const SizedBox.square(
              dimension: 44,
              child: Icon(Icons.close_rounded, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ligne « numéro WhatsApp » d'une carte utilisateur : affiche le numéro
/// complet E.164 (indicatif pays + numéro local) et le copie dans le
/// presse-papier au tap. Si le compte n'a pas de numéro, affiche un placeholder
/// discret.
class _WhatsappLine extends StatelessWidget {
  const _WhatsappLine({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    // `whatsapp_number` est stocké au format E.164 → on l'affiche tel quel
    // (ne pas re-préfixer l'indicatif, ça le doublerait).
    final e164 = profile.whatsappNumber?.trim() ?? '';
    if (e164.isEmpty) {
      return Text('WhatsApp : —', style: ArenaText.mono);
    }
    return InkWell(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: e164));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Numéro copié : $e164')),
        );
      },
      borderRadius: BorderRadius.circular(ArenaRadius.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            const Icon(
              Icons.phone_outlined,
              size: 18,
              color: ArenaColors.statusOk,
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  e164,
                  style: ArenaText.mono.copyWith(fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: ArenaSpacing.md),
            const Icon(
              Icons.copy_outlined,
              size: 16,
              color: ArenaColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _UserCard extends ConsumerWidget {
  const _UserCard({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banned = !profile.isActive;
    final permaBanned = profile.permanentBan;
    final kycPending = profile.kycStatus == 'pending';
    final (String badge, Color accent, ArenaAvatarColor avatar) = permaBanned
        ? ('BANNI À VIE', ArenaColors.neonRed, ArenaAvatarColor.red)
        : banned
            ? ('BANNI', ArenaColors.neonRed, ArenaAvatarColor.red)
            : kycPending
                ? ('KYC', ArenaColors.statusWarn, ArenaAvatarColor.orange)
                : profile.isAdmin
                    ? ('ADMIN', ArenaColors.signalBlue, ArenaAvatarColor.blue)
                    : ('ACTIF', ArenaColors.statusOk, ArenaAvatarColor.green);

    return ArenaCard(
      borderColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SuperHead(
            avatar: ArenaAvatar(
              initials: profile.username.isEmpty
                  ? '?'
                  : profile.username[0].toUpperCase(),
              color: avatar,
              size: ArenaAvatarSize.lg,
            ),
            tag: SuperTag(badge, color: accent),
            children: [
              SuperName(profile.username, maxLines: null),
              Text(profile.email ?? '—', style: ArenaText.bodyMuted),
              if (profile.age != null)
                Text(
                  '🎂 ${profile.age} ans',
                  style: ArenaText.bodyMuted,
                ),
            ],
          ),
          SuperAdminFreeCreditsLine(
            playerId: profile.id,
            username: profile.username,
          ),
          Row(
            children: [
              Expanded(child: _WhatsappLine(profile: profile)),
              IconButton(
                tooltip: 'Envoyer un message',
                icon: const Icon(
                  Icons.chat_bubble_outline,
                  color: ArenaColors.bone,
                ),
                onPressed: () =>
                    context.go(AdminRoutes.superChatThreadPath(profile.id)),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Row(
            children: [
              Expanded(
                child: ArenaButton(
                  label: banned ? '✓ DÉBANNIR' : '🚫 BANNIR',
                  variant: banned
                      ? ArenaButtonVariant.success
                      : ArenaButtonVariant.danger,
                  fullWidth: true,
                  onPressed: () => _toggleBan(context, ref),
                ),
              ),
              if (kycPending) ...[
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: ArenaButton(
                    label: '✅ KYC OK',
                    variant: ArenaButtonVariant.success,
                    fullWidth: true,
                    onPressed: () => _overrideKyc(context, ref, 'verified'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBan(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final shouldBan = profile.isActive;
    final totpOk = await TotpGate.confirm(
      context,
      ref,
      reason: shouldBan
          ? 'Bannir ${profile.username}'
          : 'Débannir ${profile.username}',
    );
    if (!totpOk) return;
    if (!context.mounted) return;
    final repo = ref.read(adminUsersRepositoryProvider);
    final audit = ref.read(adminAuditLogRepositoryProvider);
    try {
      if (shouldBan) {
        await repo.ban(profile.id);
        await audit.record(
          adminId: adminId,
          action: 'user_banned',
          targetType: 'profile',
          targetId: profile.id,
          beforeState: {'is_active': true},
          afterState: {'is_active': false},
        );
      } else {
        await repo.unban(profile.id);
        await audit.record(
          adminId: adminId,
          action: 'user_unbanned',
          targetType: 'profile',
          targetId: profile.id,
          beforeState: {'is_active': false},
          afterState: {'is_active': true},
        );
      }
      ref.invalidate(adminUsersProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shouldBan
                ? '${profile.username} banni.'
                : '${profile.username} débanni.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }

  Future<void> _overrideKyc(
    BuildContext context,
    WidgetRef ref,
    String status,
  ) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final totpOk = await TotpGate.confirm(
      context,
      ref,
      reason: 'Override KYC → $status pour ${profile.username}',
    );
    if (!totpOk) return;
    if (!context.mounted) return;
    try {
      await ref
          .read(adminUsersRepositoryProvider)
          .overrideKyc(userId: profile.id, status: status);
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'user_kyc_overridden',
        targetType: 'profile',
        targetId: profile.id,
        afterState: {'kyc_status': status},
      );
      ref.invalidate(adminUsersProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('KYC → $status pour ${profile.username}.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }
}
