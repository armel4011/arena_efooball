import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

/// Pastille de statut pleine : reste lisible sur une surface déjà teintée de
/// la même couleur (contrairement à `ArenaBadge`, translucide).
class AdminStatusPill extends StatelessWidget {
  const AdminStatusPill({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          gradient: ArenaUltra.button(color),
          borderRadius: BorderRadius.circular(ArenaRadius.round),
        ),
        child: Text(
          label.toUpperCase(),
          style: ArenaText.badge.copyWith(
            color: color.computeLuminance() > 0.3
                ? ArenaColors.void_
                : ArenaColors.bone,
          ),
        ),
      );
}
