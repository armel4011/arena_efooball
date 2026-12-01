import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/models/reintegration_request.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/data/repositories/reintegration_requests_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_totp_gate.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Super-admin · Réintégration (desktop) — demandes des utilisateurs
/// bannis à vie (canal « Arena Requête »), avec traitement
/// approuver / refuser protégé par le step-up TOTP.
///
/// Réutilise [pendingReintegrationRequestsProvider],
/// [reintegrationRequestsRepositoryProvider],
/// [adminAuditLogRepositoryProvider] et [profileRepositoryProvider]
/// (mêmes providers que le mobile).
class DesktopReintegrationPage extends ConsumerWidget {
  const DesktopReintegrationPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsAsync = ref.watch(pendingReintegrationRequestsProvider);

    return DeskPage(
      title: 'DEMANDES DE RÉINTÉGRATION',
      actions: [
        DeskRefresh(
          onPressed: () => ref.invalidate(pendingReintegrationRequestsProvider),
        ),
      ],
      child: requestsAsync.when(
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
              color: ArenaColors.statusOk,
              message: 'Aucune requête en attente.',
            );
          }
          return DeskGridList(
            itemCount: list.length,
            itemBuilder: (_, i) => _RequestCard(request: list[i]),
          );
        },
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.request});

  final ReintegrationRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(_requestUserProvider(request.userId));
    final overdue = request.isOverdue;
    final accent = overdue ? ArenaColors.statusWarn : ArenaColors.signalBlue;

    final user = profileAsync.valueOrNull;
    return DeskCard(
      accent: accent,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DesktopAvatar(
                name: user?.username ?? '',
                color: accent,
                size: 68,
              ),
              const SizedBox(width: ArenaSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    profileAsync.when(
                      loading: () => Text('Chargement…', style: deskMuted),
                      error: (_, __) =>
                          Text('Utilisateur introuvable', style: deskMuted),
                      data: (p) =>
                          DeskName(p?.username ?? '— inconnu —', size: 42),
                    ),
                    if (user != null) Text(user.email ?? '—', style: deskMuted),
                    Text(
                      'Soumis le ${_formatDate(request.createdAt)}',
                      style: ArenaText.monoSmall.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              DeskBadge(overdue ? 'EN RETARD' : 'EN ATTENTE', color: accent),
            ],
          ),
          const SizedBox(height: ArenaSpacing.xl),
          Text('MESSAGE', style: deskOverline),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            request.message,
            style: deskBody.copyWith(fontSize: 18, height: 1.4),
          ),
          const Spacer(),
          const SizedBox(height: ArenaSpacing.xxl),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: DeskButton(
                  label: 'Approuver',
                  icon: FluentIcons.check_mark,
                  color: ArenaColors.statusOk,
                  large: true,
                  expand: true,
                  onPressed: () => _approve(context, ref),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DeskButton(
                  label: 'Refuser',
                  solid: false,
                  large: true,
                  expand: true,
                  onPressed: () => _reject(context, ref),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Approuver la réintégration',
    );
    if (!totpOk || !context.mounted) return;
    final reason = await _askReason(
      context,
      title: 'Approuver la requête',
      hint: 'Note interne (optionnelle)…',
      required: false,
    );
    if (reason == null || !context.mounted) return;
    try {
      await ref.read(reintegrationRequestsRepositoryProvider).approve(
            requestId: request.id,
            adminId: adminId,
            reason: reason,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'reintegration_approved',
        targetType: 'reintegration_request',
        targetId: request.id,
        afterState: {
          'user_id': request.userId,
          if (reason.isNotEmpty) 'reason': reason,
        },
      );
      ref.invalidate(pendingReintegrationRequestsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Réintégration approuvée.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final reason = await _askReason(
      context,
      title: 'Refuser la requête',
      hint: "Motif du refus (obligatoire, visible par l'utilisateur)…",
      required: true,
    );
    if (reason == null || !context.mounted) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Refuser la réintégration',
    );
    if (!totpOk || !context.mounted) return;
    try {
      await ref.read(reintegrationRequestsRepositoryProvider).reject(
            requestId: request.id,
            adminId: adminId,
            reason: reason,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'reintegration_rejected',
        targetType: 'reintegration_request',
        targetId: request.id,
        afterState: {'user_id': request.userId, 'reason': reason},
      );
      ref.invalidate(pendingReintegrationRequestsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Requête refusée.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<String?> _askReason(
    BuildContext context, {
    required String title,
    required String hint,
    required bool required,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: Text(title),
        content: TextBox(
          padding: kDesktopFieldPadding,
          decoration: kDesktopFieldDecoration,
          foregroundDecoration: kDesktopFieldBorder,
          controller: controller,
          placeholder: hint,
          maxLines: 4,
          autofocus: true,
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final v = controller.text.trim();
              if (required && v.isEmpty) return;
              Navigator.of(ctx).pop(v);
            },
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    return result;
  }

  static String _formatDate(DateTime? date) {
    if (date == null) return '—';
    return DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal());
  }
}

/// Cache local du profil associé à une requête. AutoDispose pour ne pas
/// fuir les profils des requêtes traitées entre les sessions admin.
final _requestUserProvider =
    FutureProvider.autoDispose.family<Profile?, String>((ref, userId) {
  return ref.watch(profileRepositoryProvider).getById(userId);
});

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
