import 'package:arena/core/services/web_push_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Version web : invite à activer les notifications (le navigateur — iOS en
/// particulier — n'accepte la demande qu'après un tap).
class WebPushBanner extends ConsumerWidget {
  const WebPushBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(webPushControllerProvider).valueOrNull;
    if (status != WebPushStatus.needsPermission) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ArenaSpacing.lg,
        ArenaSpacing.sm,
        ArenaSpacing.lg,
        0,
      ),
      child: ArenaSurface(
        accent: ArenaColors.signalBlue,
        padding: const EdgeInsets.all(ArenaSpacing.md),
        onTap: () => ref.read(webPushControllerProvider.notifier).enable(),
        child: Row(
          children: [
            const ArenaIconTile(
              icon: Icons.notifications_active_outlined,
              size: 44,
            ),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.webPushBannerTitle,
                    style: ArenaText.h3.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.webPushBannerBody,
                    style: ArenaTypography.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: ArenaColors.bone),
          ],
        ),
      ),
    );
  }
}
