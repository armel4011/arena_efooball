import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_gift.dart';
import 'package:flutter/widgets.dart';

/// Lots physiques dans le wizard de compétition (mobile + console Windows).
///
/// Seules les places individuelles 1 à 4 peuvent recevoir un lot ; les blocs
/// 5-8, 9-16… restent en argent. Un rang cadeau vaut 0 dans la répartition.
const int kGiftableRanks = 4;

/// Saisie d'un lot pour un rang (contrôleurs + photo déjà envoyée).
class GiftRankDraft {
  GiftRankDraft(this.rank);

  final int rank;
  bool isGift = false;
  final TextEditingController titleCtrl = TextEditingController();
  final TextEditingController descriptionCtrl = TextEditingController();
  final TextEditingController valueCtrl = TextEditingController();
  bool cashAlternativeAllowed = false;
  final TextEditingController cashAlternativeCtrl = TextEditingController();

  /// URL publique de la photo (bucket `competition-media`), une fois envoyée.
  String? photoUrl;

  void dispose() {
    titleCtrl.dispose();
    descriptionCtrl.dispose();
    valueCtrl.dispose();
    cashAlternativeCtrl.dispose();
  }

  void loadFrom(CompetitionGift g) {
    isGift = true;
    titleCtrl.text = g.title;
    descriptionCtrl.text = g.description ?? '';
    valueCtrl.text = g.estimatedValue?.round().toString() ?? '';
    cashAlternativeAllowed = g.allowsCashAlternative;
    cashAlternativeCtrl.text =
        g.allowsCashAlternative ? g.cashAlternative!.round().toString() : '';
    photoUrl = g.photoUrl;
  }

  /// Problème bloquant pour ce lot, ou null s'il est valide.
  String? get error {
    if (!isGift) return null;
    final title = titleCtrl.text.trim();
    if (title.length < 2) return 'Donne un nom au lot de la place $rank.';
    if (title.length > 80) return 'Nom du lot $rank : 80 caractères au plus.';
    if (descriptionCtrl.text.trim().length > 280) {
      return 'Description du lot $rank : 280 caractères au plus.';
    }
    final value = valueCtrl.text.trim();
    if (value.isNotEmpty && (int.tryParse(value) ?? -1) < 0) {
      return 'Valeur du lot $rank : montant invalide.';
    }
    if (cashAlternativeAllowed &&
        (int.tryParse(cashAlternativeCtrl.text.trim()) ?? 0) <= 0) {
      return "Indique le montant de l'équivalent en argent du lot $rank.";
    }
    return null;
  }

  CompetitionGift? toGift() {
    if (!isGift) return null;
    final desc = descriptionCtrl.text.trim();
    final value = int.tryParse(valueCtrl.text.trim());
    final cash = int.tryParse(cashAlternativeCtrl.text.trim());
    return CompetitionGift(
      rank: rank,
      title: titleCtrl.text.trim(),
      description: desc.isEmpty ? null : desc,
      photoUrl: photoUrl,
      estimatedValue: value?.toDouble(),
      cashAlternative: cashAlternativeAllowed && cash != null && cash > 0
          ? cash.toDouble()
          : null,
    );
  }
}

/// Lots des places 1 à [kGiftableRanks] + sponsor facultatif.
class GiftPrizesDraft {
  GiftPrizesDraft()
      : ranks = [for (var r = 1; r <= kGiftableRanks; r++) GiftRankDraft(r)];

  final List<GiftRankDraft> ranks;
  final TextEditingController sponsorNameCtrl = TextEditingController();
  String? sponsorLogoUrl;

  void dispose() {
    for (final r in ranks) {
      r.dispose();
    }
    sponsorNameCtrl.dispose();
  }

  void loadFrom(Competition c) {
    for (final g in c.prizeGifts) {
      if (g.rank >= 1 && g.rank <= kGiftableRanks) {
        ranks[g.rank - 1].loadFrom(g);
      }
    }
    sponsorNameCtrl.text = c.sponsorName ?? '';
    sponsorLogoUrl = c.sponsorLogoUrl;
  }

  /// Rangs « cadeau » parmi les [rewardedCount] places récompensées.
  Set<int> giftRanks(int rewardedCount) => {
        for (final r in ranks)
          if (r.isGift && r.rank <= rewardedCount) r.rank,
      };

  List<CompetitionGift> gifts(int rewardedCount) => [
        for (final r in ranks)
          if (r.isGift && r.rank <= rewardedCount) r.toGift()!,
      ];

  /// Premier problème bloquant, ou null.
  String? error(int rewardedCount) {
    for (final r in ranks) {
      if (r.rank > rewardedCount) continue;
      final e = r.error;
      if (e != null) return e;
    }
    if (sponsorNameCtrl.text.trim().length > 60) {
      return 'Nom du sponsor : 60 caractères au plus.';
    }
    return null;
  }

  String? get sponsorName {
    final n = sponsorNameCtrl.text.trim();
    return n.isEmpty ? null : n;
  }
}
