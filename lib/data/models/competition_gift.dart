import 'package:freezed_annotation/freezed_annotation.dart';

part 'competition_gift.freezed.dart';
part 'competition_gift.g.dart';

/// Lot physique attribué à un rang d'une compétition (élément de la colonne
/// `competitions.prize_gifts`). Un rang « cadeau » vaut 0 dans
/// `prize_distribution` : aucun versement Mobile Money n'est généré pour lui.
///
/// [cashAlternative] non nul = l'admin autorise le gagnant à demander ce
/// montant en argent à la place de l'objet.
@Freezed(fromJson: true, toJson: true)
sealed class CompetitionGift with _$CompetitionGift {
  const factory CompetitionGift({
    required int rank,
    required String title,
    String? description,
    String? photoUrl,
    double? estimatedValue,
    double? cashAlternative,
  }) = _CompetitionGift;

  const CompetitionGift._();

  factory CompetitionGift.fromJson(Map<String, dynamic> json) =>
      _$CompetitionGiftFromJson(json);

  bool get allowsCashAlternative =>
      cashAlternative != null && cashAlternative! > 0;
}
