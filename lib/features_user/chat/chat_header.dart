import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// En-tête ULTRA+ commun aux trois fils (match, ami, support) : retour en
/// verre, identité en grand titre chromé, appel éventuel.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    required this.title,
    required this.onBack,
    this.avatar,
    this.subtitle,
    this.subtitleStyle,
    this.onIdentityTap,
    this.onCall,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final Widget? avatar;
  final String? subtitle;
  final TextStyle? subtitleStyle;
  final VoidCallback? onIdentityTap;

  /// `null` : pas d'appel dans ce fil (support).
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.lg,
        vertical: ArenaSpacing.sm,
      ),
      child: Row(
        children: [
          ChatGlassButton(icon: Icons.arrow_back, onTap: onBack),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: InkWell(
              onTap: onIdentityTap,
              borderRadius: BorderRadius.circular(ArenaRadius.md),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    if (avatar != null) ...[
                      avatar!,
                      const SizedBox(width: ArenaSpacing.md),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ArenaChromeText(
                            title,
                            style: ArenaText.appBarTitle,
                            fit: true,
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              style: subtitleStyle ?? ArenaText.bodyMuted,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onCall != null) ...[
            const SizedBox(width: ArenaSpacing.md),
            ChatGlassButton(icon: Icons.call_outlined, onTap: onCall!),
          ],
        ],
      ),
    );
  }
}

/// Bouton carré en verre, 44 px.
class ChatGlassButton extends StatelessWidget {
  const ChatGlassButton({required this.icon, required this.onTap, super.key});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        radius: 14,
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Icon(icon, size: 20, color: ArenaColors.bone),
        ),
      );
}

/// Feuille « galerie / appareil photo » du composer. Renvoie la source.
class ChatAttachSheet extends StatelessWidget {
  const ChatAttachSheet({
    required this.galleryLabel,
    required this.cameraLabel,
    super.key,
  });

  final String galleryLabel;
  final String cameraLabel;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: ArenaRowGroup(
            indent: 48,
            children: [
              ArenaListRow(
                icon: Icons.photo_library_outlined,
                title: galleryLabel,
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ArenaListRow(
                icon: Icons.photo_camera_outlined,
                title: cameraLabel,
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            ],
          ),
        ),
      );
}
