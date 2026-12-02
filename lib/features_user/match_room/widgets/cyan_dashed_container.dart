import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

/// Surface teintée cyan encadrant la zone « code room » du match flow.
class CyanDashedContainer extends StatelessWidget {
  const CyanDashedContainer({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ArenaSurface(accent: ArenaColors.gameEfoot, child: child);
}
