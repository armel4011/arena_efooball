import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/dispute.dart';
import 'package:arena/data/repositories/admin/admin_disputes_repository.dart';
import 'package:arena/features_admin/matches_admin/admin_status_pill.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Liste des litiges ouverts — point d'entrée vers l'écran de résolution
/// `AdminDisputesPage` (route `/disputes/:matchId`).
///
/// Avant cet écran, la page de résolution n'avait AUCUN point d'entrée dans
/// l'app admin mobile (seule la route paramétrée existait) : les litiges
/// — et l'affichage des preuves — étaient inaccessibles. On liste ici
/// `adminOpenDisputesProvider` (polling) ; un tap ouvre le litige du match.
class AdminDisputesListPage extends ConsumerWidget {
  const AdminDisputesListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disputes = ref.watch(adminOpenDisputesProvider);

    return Scaffold(
      appBar: const ArenaAppBar(title: 'LITIGES'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        image: ArenaVisuals.duel,
        child: SafeArea(
          child: disputes.when(
            loading: () =>
                const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(ArenaSpacing.lg),
                child: Text(
                  arenaErrorMessage(e),
                  textAlign: TextAlign.center,
                  style: ArenaText.body.copyWith(color: ArenaColors.silver),
                ),
              ),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Text(
                    'Aucun litige ouvert.',
                    style:
                        ArenaText.body.copyWith(color: ArenaColors.silver),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(ArenaSpacing.lg),
                itemCount: list.length + 1,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: ArenaSpacing.md),
                itemBuilder: (context, i) => i == 0
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: ArenaBigValue(
                          '${list.length}',
                          color: null,
                          size: 120,
                        ),
                      )
                    : _DisputeTile(dispute: list[i - 1]),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DisputeTile extends StatelessWidget {
  const _DisputeTile({required this.dispute});

  final Dispute dispute;

  @override
  Widget build(BuildContext context) {
    final matchShort =
        'M-${dispute.matchId.substring(0, 6).toUpperCase()}';
    final escalated = dispute.status == 'escalated';
    return Semantics(
      button: true,
      child: ArenaSurface(
        accent: escalated ? ArenaColors.neonRed : ArenaColors.statusWarn,
        onTap: () => context.push(AdminRoutes.disputePath(dispute.matchId)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (escalated)
                  const ArenaBadge(
                    label: 'ESCALADÉ',
                    variant: ArenaBadgeVariant.live,
                  )
                else
                  const AdminStatusPill(
                    label: 'OUVERT',
                    color: ArenaColors.statusWarn,
                  ),
                Text(matchShort, style: ArenaText.mono),
              ],
            ),
            const SizedBox(height: ArenaSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    dispute.reason ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ArenaText.h1.copyWith(fontSize: 26),
                  ),
                ),
                const SizedBox(width: ArenaSpacing.sm),
                const Icon(Icons.arrow_forward, color: ArenaColors.bone),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
