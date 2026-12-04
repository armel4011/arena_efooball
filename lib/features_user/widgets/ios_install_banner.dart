import 'package:arena/core/services/web_install.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Version web sur iPhone ouverte dans le navigateur : invite à ajouter ARENA
/// à l'écran d'accueil (iOS ne le propose jamais de lui-même, et les
/// notifications n'y marchent que depuis l'icône). Invisible ailleurs.
class IosInstallBanner extends StatelessWidget {
  const IosInstallBanner({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (!isIosBrowserTab()) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: padding,
      child: ArenaSurface(
        accent: ArenaColors.signalBlue,
        padding: const EdgeInsets.all(ArenaSpacing.md),
        onTap: () => IosInstallSheet.show(context),
        child: Row(
          children: [
            const ArenaIconTile(icon: Icons.add_to_home_screen, size: 44),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.iosInstallBannerTitle,
                    style: ArenaText.h3.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.iosInstallBannerBody,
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

/// Les 3 étapes d'ajout à l'écran d'accueil sur iPhone.
class IosInstallSheet extends StatelessWidget {
  const IosInstallSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: ArenaColors.carbon,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => const IosInstallSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final steps = <(IconData, String)>[
      (Icons.ios_share, l10n.iosInstallStep1),
      (Icons.add_box_outlined, l10n.iosInstallStep2),
      (Icons.touch_app_outlined, l10n.iosInstallStep3),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ArenaSpacing.xl,
          ArenaSpacing.xl,
          ArenaSpacing.xl,
          ArenaSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.iosInstallSheetTitle, style: ArenaText.h2),
            const SizedBox(height: ArenaSpacing.lg),
            for (var i = 0; i < steps.length; i++) ...[
              Row(
                children: [
                  ArenaIconTile(icon: steps[i].$1, size: 44),
                  const SizedBox(width: ArenaSpacing.md),
                  Expanded(
                    child: Text(
                      '${i + 1}. ${steps[i].$2}',
                      style: ArenaText.body,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ArenaSpacing.md),
            ],
            Text(l10n.iosInstallSheetNote, style: ArenaText.small),
            const SizedBox(height: ArenaSpacing.lg),
            ArenaButton(
              label: l10n.iosInstallSheetClose,
              fullWidth: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
