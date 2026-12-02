import 'dart:io';

import 'package:arena/core/router/admin_desktop_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_users_repository.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_audience_filters.dart';
import 'package:arena/features_admin_desktop/shared/desktop_totp_gate.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_free_credits_history_page.dart'
    show DeskFreeCreditsBadge;
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/whatsapp_export.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Super-admin · Utilisateurs (desktop) — tableau des utilisateurs avec
/// recherche, filtres (statut, pays) et actions (bannir / débannir,
/// override KYC), protégées par le step-up TOTP.
///
/// Réutilise [adminUsersProvider], [AdminUsersFilter],
/// [adminUsersRepositoryProvider] et [adminAuditLogRepositoryProvider]
/// (mêmes providers que le mobile).
class DesktopUsersPage extends ConsumerStatefulWidget {
  const DesktopUsersPage({super.key});

  @override
  ConsumerState<DesktopUsersPage> createState() => _DesktopUsersPageState();
}

class _DesktopUsersPageState extends ConsumerState<DesktopUsersPage> {
  final _searchController = TextEditingController();
  AdminUsersFilter _filter = const AdminUsersFilter();
  bool _exporting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Exporte en CSV les numéros WhatsApp des utilisateurs correspondant aux
  /// filtres actuellement appliqués (pays, statut, activité, compétition…).
  /// Limite élevée pour récupérer TOUT le sous-ensemble filtré.
  Future<void> _exportWhatsapp() async {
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
      // ⚠️ Sur desktop (Windows/macOS/Linux), FilePicker.saveFile IGNORE le
      // paramètre `bytes` : il ne fait qu'ouvrir la boîte de dialogue et
      // renvoyer le chemin choisi, sans jamais écrire le fichier. On écrit
      // donc nous-mêmes les octets. (Sur mobile, à l'inverse, `bytes` est
      // écrit par le plugin via SAF — mais cette page est desktop-only.)
      // Écrit avant le check `mounted` pour ne pas perdre le fichier si le
      // widget se démonte pendant l'ouverture du dialogue.
      if (savedPath != null) {
        await File(savedPath).writeAsBytes(bytes, flush: true);
      }
      if (!mounted) return;
      await displayInfoBar(
        context,
        builder: (ctx, close) => InfoBar(
          title: Text(
            savedPath == null
                ? 'Export annulé.'
                : '${users.length} numéros exportés',
          ),
          severity: savedPath == null
              ? InfoBarSeverity.warning
              : InfoBarSeverity.success,
          onClose: close,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      await displayInfoBar(
        context,
        builder: (ctx, close) => InfoBar(
          title: const Text('Export WhatsApp échoué'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
          onClose: close,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(adminUsersProvider(_filter));
    final compsAsync = ref.watch(filterableCompetitionsProvider);

    return DeskPage(
      title: 'UTILISATEURS',
      actions: [
        DeskRefresh(onPressed: () => ref.invalidate(adminUsersProvider)),
        DeskButton(
          label: 'Exporter WhatsApp',
          icon: FluentIcons.download,
          solid: false,
          color: ArenaColors.signalBlue,
          onPressed: _exporting ? null : _exportWhatsapp,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Les filtres défilent seuls si la fenêtre est basse : la liste
          // garde toujours la moitié de la hauteur.
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: DesktopAudienceFilters(
                filter: _filter,
                searchCtrl: _searchController,
                competitions: compsAsync.valueOrNull ?? const [],
                searchPlaceholder: 'Rechercher username, email…',
                onFilterChanged: (f) => setState(() => _filter = f),
              ),
            ),
          ),
          const SizedBox(height: ArenaSpacing.lg),
          Expanded(
            child: usersAsync.when(
              loading: () => const Center(child: ProgressRing()),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: InfoBar(
                  title: const Text('Erreur de chargement'),
                  content: Text('$e'),
                  severity: InfoBarSeverity.error,
                ),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return const DeskEmpty(
                    icon: FluentIcons.people,
                    message: 'Aucun utilisateur pour ces filtres.',
                  );
                }
                return DeskGridList(
                  itemCount: list.length,
                  itemBuilder: (_, i) => _UserCard(profile: list[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Ligne « numéro WhatsApp » d'une carte utilisateur (desktop) : affiche le
/// numéro complet E.164 (indicatif pays + numéro local) et le copie dans le
/// presse-papier au clic. Placeholder discret si le compte n'a pas de numéro.
class _WhatsappLine extends StatelessWidget {
  const _WhatsappLine({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    // `whatsapp_number` est stocké au format E.164 → affichage tel quel
    // (ne pas re-préfixer l'indicatif, ça le doublerait).
    final e164 = profile.whatsappNumber?.trim() ?? '';
    if (e164.isEmpty) {
      return Text('WhatsApp : —', style: deskMuted);
    }

    return Tooltip(
      message: 'Cliquer pour copier',
      child: GestureDetector(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: e164));
          if (!context.mounted) return;
          await displayInfoBar(
            context,
            builder: (ctx, close) => InfoBar(
              title: Text('Numéro copié : $e164'),
              severity: InfoBarSeverity.success,
              onClose: close,
            ),
          );
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                FluentIcons.phone,
                size: 13,
                color: ArenaColors.statusOk,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(e164, style: ArenaText.mono.copyWith(fontSize: 13)),
              ),
              const SizedBox(width: 8),
              const Icon(
                FluentIcons.copy,
                size: 13,
                color: ArenaColors.silver,
              ),
            ],
          ),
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
    final accent = banned
        ? ArenaColors.neonRed
        : kycPending
            ? ArenaColors.statusWarn
            : null;

    final (badgeLabel, badgeColor) = permaBanned
        ? ('BANNI À VIE', ArenaColors.neonRed)
        : banned
            ? ('BANNI', ArenaColors.neonRed)
            : kycPending
                ? ('KYC', ArenaColors.statusWarn)
                : profile.isAdmin
                    ? ('ADMIN', ArenaColors.signalBlue)
                    : ('ACTIF', ArenaColors.statusOk);

    return DeskCard(
      accent: accent ?? (profile.isAdmin ? badgeColor : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DesktopAvatar(
                name: profile.username,
                color: badgeColor,
                size: 60,
              ),
              const SizedBox(width: ArenaSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DeskName(profile.username, size: 34),
                    Text(profile.email ?? '—', style: deskMuted),
                    const SizedBox(height: ArenaSpacing.xs),
                    Wrap(
                      spacing: ArenaSpacing.lg,
                      runSpacing: ArenaSpacing.xs,
                      children: [
                        _WhatsappLine(profile: profile),
                        if (profile.age != null)
                          Text('🎂 ${profile.age} ans', style: deskMuted),
                        DeskFreeCreditsBadge(playerId: profile.id),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              DeskBadge(badgeLabel, color: badgeColor),
            ],
          ),
          const Spacer(),
          const SizedBox(height: ArenaSpacing.lg),
          Row(
            children: [
              // Chat individuel admin→user (même flux que le bouton
              // chat_bubble du mobile) : ouvre /super/messages/<userId>.
              Expanded(
                child: DeskButton(
                  label: 'Message',
                  icon: FluentIcons.chat,
                  solid: false,
                  color: ArenaColors.silver,
                  expand: true,
                  onPressed: () => context.go(
                    AdminDesktopRoutes.superChatThreadPath(profile.id),
                  ),
                ),
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: DeskButton(
                  label: 'Gratuites',
                  icon: FluentIcons.giftbox,
                  solid: false,
                  color: ArenaColors.statusOk,
                  expand: true,
                  onPressed: () => context.go(
                    AdminDesktopRoutes.superFreeCreditsHistoryPath(
                      profile.id,
                      profile.username,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: DeskButton(
                  label: banned ? 'Débannir' : 'Bannir',
                  icon: banned ? FluentIcons.check_mark : FluentIcons.blocked2,
                  color: banned ? ArenaColors.statusOk : ArenaColors.neonRed,
                  expand: true,
                  onPressed: () => _toggleBan(context, ref),
                ),
              ),
              if (kycPending) ...[
                const SizedBox(width: ArenaSpacing.md),
                Expanded(
                  child: DeskButton(
                    label: 'Valider KYC',
                    icon: FluentIcons.verified_brand,
                    color: ArenaColors.statusOk,
                    expand: true,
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
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: shouldBan
          ? 'Bannir ${profile.username}'
          : 'Débannir ${profile.username}',
    );
    if (!totpOk || !context.mounted) return;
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
      await _showResult(
        context,
        shouldBan
            ? '${profile.username} banni.'
            : '${profile.username} débanni.',
        isError: false,
      );
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _overrideKyc(
    BuildContext context,
    WidgetRef ref,
    String status,
  ) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Override KYC → $status pour ${profile.username}',
    );
    if (!totpOk || !context.mounted) return;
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
      await _showResult(
        context,
        'KYC → $status pour ${profile.username}.',
        isError: false,
      );
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }
}

Future<void> _showResult(
  BuildContext context,
  String message, {
  required bool isError,
}) async {
  await displayInfoBar(
    context,
    builder: (ctx, close) => InfoBar(
      title: Text(isError ? 'Échec' : 'Succès'),
      content: Text(message),
      severity: isError ? InfoBarSeverity.error : InfoBarSeverity.success,
      onClose: close,
    ),
  );
}
