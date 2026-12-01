import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/shared/desktop_window_controls.dart';
import 'package:fluent_ui/fluent_ui.dart';

/// Gabarit commun des écrans d'auth desktop : fond void Arena, carte
/// Fluent centrée avec le branding ARENA ADMIN en tête.
class DesktopAuthScaffold extends StatelessWidget {
  const DesktopAuthScaffold({
    required this.title,
    required this.child,
    this.subtitle,
    super.key,
  });

  /// Titre affiché sous le logo (ex. « Connexion »).
  final String title;

  /// Sous-titre optionnel (instructions).
  final String? subtitle;

  /// Contenu du formulaire.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DesktopUltraBackground(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final split = constraints.maxWidth >= 860;
          return Stack(
            children: [
              if (split)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: constraints.maxWidth * 0.5,
                  child: const _BrandPanel(),
                ),
              Positioned.fill(
                left: split ? constraints.maxWidth * 0.5 : 0,
                top: 36,
                child: _buildBody(showBrand: !split),
              ),
              // Barre de fenêtre (drag + réduire/agrandir/fermer) — la barre
              // native est masquée, ces écrans vivent hors du shell Fluent.
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: DesktopWindowDragStrip(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBody({required bool showBrand}) {
    final size = title.length <= 10
        ? 104.0
        : title.length <= 16
            ? 84.0
            : 64.0;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ArenaDesktop.pagePadding),
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: ArenaDesktop.formMaxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showBrand) ...[
                const Center(child: DesktopBrand(size: 40)),
                const SizedBox(height: ArenaSpacing.xl),
              ],
              Semantics(
                header: true,
                child: ArenaChromeText(
                  title,
                  style: ArenaText.display.copyWith(fontSize: size),
                ),
              ),
              if (subtitle != null) ...[
                Text(
                  subtitle!,
                  style: ArenaText.bodyMuted.copyWith(fontSize: 14),
                ),
              ],
              const SizedBox(height: 24),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Moitié gauche : marque et bouclier 3D.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: LayoutBuilder(
              builder: (context, c) => ArenaOrb(
                asset: ArenaVisuals.shield,
                size: c.biggest.shortestSide * 0.98,
              ),
            ),
          ),
          const Positioned(
            left: 44,
            top: 36,
            child: DesktopBrand(size: 40),
          ),
        ],
      );
}
