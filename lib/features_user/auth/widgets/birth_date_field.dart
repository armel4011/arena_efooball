import 'package:arena/core/theme/arena_theme.dart';
import 'package:flutter/material.dart';

/// Âge minimum pour jouer sur Arena (compétitions avec argent réel).
const int kMinPlayerAge = 18;

/// `true` si [birthDate] donne au moins [minAge] ans révolus aujourd'hui.
bool isAdult(DateTime? birthDate, {int minAge = kMinPlayerAge, DateTime? now}) {
  final b = birthDate;
  if (b == null) return false;
  final today = now ?? DateTime.now();
  var age = today.year - b.year;
  if (today.month < b.month ||
      (today.month == b.month && today.day < b.day)) {
    age--;
  }
  return age >= minAge;
}

/// Date au format attendu par la colonne `profiles.birth_date` (AAAA-MM-JJ).
String birthDateToSql(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Champ « date de naissance » : tappable → `showDatePicker`. Le sélecteur
/// borne `lastDate` à aujourd'hui − [minAge] ans → impossible de choisir une
/// date rendant l'utilisateur trop jeune (Arena = jeu en argent réel).
class BirthDateField extends StatelessWidget {
  const BirthDateField({
    required this.value,
    required this.onChanged,
    required this.enabled,
    required this.minAge,
    required this.invalid,
    super.key,
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;
  final int minAge;
  final bool invalid;

  String _fmt(DateTime d) => '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final latest = DateTime(now.year - minAge, now.month, now.day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Date de naissance', style: ArenaTypography.labelMedium),
        const SizedBox(height: ArenaSpacing.sm),
        InkWell(
          borderRadius: BorderRadius.circular(ArenaRadius.lg),
          onTap: enabled
              ? () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate:
                        value ?? DateTime(now.year - 20, now.month, now.day),
                    firstDate: DateTime(now.year - 120),
                    lastDate: latest,
                    helpText: 'Ta date de naissance',
                  );
                  if (picked != null) onChanged(picked);
                }
              : null,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.md,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: ArenaColors.blackPure,
              borderRadius: BorderRadius.circular(ArenaRadius.lg),
              border: Border.all(
                color: invalid ? ArenaColors.neonRed : ArenaColors.borderHi,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.cake_outlined,
                  color: ArenaColors.silver,
                  size: 20,
                ),
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: Text(
                    value == null
                        ? 'Choisir ta date de naissance'
                        : _fmt(value!),
                    style: ArenaTypography.bodyLarge.copyWith(
                      color: value == null ? ArenaColors.silver : null,
                    ),
                  ),
                ),
                const Icon(
                  Icons.calendar_today_outlined,
                  color: ArenaColors.silver,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
        if (invalid) ...[
          const SizedBox(height: 4),
          Text(
            'Tu dois avoir au moins $minAge ans pour t’inscrire.',
            style: ArenaText.small.copyWith(color: ArenaColors.neonRed),
          ),
        ],
      ],
    );
  }
}
