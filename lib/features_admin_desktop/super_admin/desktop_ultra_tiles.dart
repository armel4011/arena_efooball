part of 'desktop_ultra_parts.dart';

/// Vignette vidéo : visuel d'ambiance, icône lecture et libellé.
class DeskVideoTile extends StatelessWidget {
  const DeskVideoTile({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        accent: ArenaColors.statusOk,
        image: ArenaVisuals.duel,
        padding: EdgeInsets.zero,
        child: SizedBox.expand(
          child: Button(
            style: _bareButton(
              fg: ArenaColors.bone,
              radius: ArenaUltra.cardRadius,
              textStyle: ArenaText.cta,
              padding: const EdgeInsets.all(ArenaSpacing.sm),
            ),
            onPressed: onPressed,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.play_solid, size: 28),
                const SizedBox(height: ArenaSpacing.xs),
                Text(label),
              ],
            ),
          ),
        ),
      );
}

/// Choix exclusif présenté en carte (bouton Fluent).
class DeskChoiceCard extends StatelessWidget {
  const DeskChoiceCard({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.color,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool selected;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tint = selected ? color : ArenaColors.silver;
    return ArenaSurface(
      accent: selected ? color : null,
      edgeWidth: selected ? 2 : 1,
      padding: EdgeInsets.zero,
      child: SizedBox.expand(
        child: Button(
          style: _bareButton(
            fg: ArenaColors.bone,
            radius: ArenaUltra.cardRadius,
            textStyle: deskBody,
            padding: const EdgeInsets.all(ArenaSpacing.xl),
          ),
          onPressed: onPressed,
          child: Row(
            children: [
              ArenaIconTile(icon: icon, color: tint, size: 56),
              const SizedBox(width: ArenaSpacing.lg),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      textAlign: TextAlign.start,
                      style: ArenaText.section.copyWith(
                        fontSize: 24,
                        color: selected ? null : ArenaColors.silver,
                      ),
                    ),
                    Text(
                      subtitle,
                      textAlign: TextAlign.start,
                      style: deskBody.copyWith(fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.md),
              Icon(
                selected
                    ? FluentIcons.radio_btn_on
                    : FluentIcons.radio_btn_off,
                size: 22,
                color: tint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(ArenaUltra.cardRadius),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = color;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 13) {
        canvas.drawPath(metric.extractPath(d, d + 8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Zone pointillée de choix d'un fichier.
class DeskDropZone extends StatelessWidget {
  const DeskDropZone({
    required this.label,
    required this.onPressed,
    this.height = 130,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: ArenaUltra.tint(ArenaColors.signalBlue),
          borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
        ),
        child: CustomPaint(
          foregroundPainter:
              _DashPainter(deskLight(ArenaColors.signalBlue)),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Button(
              style: _bareButton(
                fg: ArenaColors.bone,
                radius: ArenaUltra.cardRadius,
                textStyle: ArenaText.h3.copyWith(fontSize: 14),
                padding: const EdgeInsets.all(ArenaSpacing.md),
              ),
              onPressed: onPressed,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    FluentIcons.photo2_add,
                    size: 40,
                    color: deskLight(ArenaColors.signalBlue),
                  ),
                  const SizedBox(height: ArenaSpacing.md),
                  Text(label, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      );
}
