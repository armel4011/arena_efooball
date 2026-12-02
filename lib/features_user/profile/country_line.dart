import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:flutter/material.dart';

/// Drapeau + nom du pays d'un joueur ; code brut si le pays est inconnu.
class CountryLine extends StatelessWidget {
  const CountryLine(this.code, {this.size = 12, super.key});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final known = kSupportedCountries.where((c) => c.code == code);
    return Text(
      known.isEmpty ? code : '${known.first.flag} ${known.first.name}',
      style: ArenaText.body.copyWith(
        fontSize: size,
        color: ArenaColors.pearl,
      ),
      overflow: TextOverflow.ellipsis,
    );
  }
}
