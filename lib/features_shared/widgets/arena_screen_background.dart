import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:flutter/material.dart';

/// Fond atmosphérique premium des écrans Arena.
///
/// Pose un `RadialGradient` subtil (accent à 10 % au centre haut → `void_`
/// à 70 %) sur toute la zone disponible, donnant la teinte « magazine
/// sportif » du mockup premium. Utilisé sur les écrans auth, hero, et
/// toute page qui veut un appel visuel sans surcharger le contenu.
///
/// L'accent par défaut est `signalBlue` (cohérent avec splash + onboarding) ;
/// passer un autre accent (`neonRed` pour les pages admin, `gameEfoot` /
/// `gameDraughts` / `gameFc` pour les détails compétition, etc.) sans toucher
/// au reste du layout.
class ArenaScreenBackground extends StatelessWidget {
  const ArenaScreenBackground({
    required this.child,
    this.accent = ArenaColors.signalBlue,
    this.intensity = 0.10,
    this.center = const Alignment(0, -0.4),
    this.radius = 0.9,
    this.image,
    super.key,
  });

  final Widget child;
  final Color accent;
  final double intensity;
  final Alignment center;
  final double radius;

  /// Visuel ULTRA+ affiché en haut de l'écran, fondu vers le noir.
  final String? image;

  @override
  Widget build(BuildContext context) {
    // Un décor plein écran est déjà peint derrière cet onglet.
    if (image == null && ArenaStage.covers(context)) return child;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: radius,
          colors: [
            // Teinte opaque : un dégradé d'alpha vers `void_` crée un anneau.
            Color.alphaBlend(
              accent.withValues(alpha: intensity),
              ArenaColors.void_,
            ),
            ArenaColors.void_,
          ],
          stops: const [0, 0.7],
        ),
      ),
      child: image == null
          ? child
          : Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: MediaQuery.sizeOf(context).height * 0.5,
                  child: ArenaVisual(
                    asset: image!,
                    veil: ArenaVeil.screen,
                    alignment: Alignment.topCenter,
                  ),
                ),
                child,
              ],
            ),
    );
  }
}
