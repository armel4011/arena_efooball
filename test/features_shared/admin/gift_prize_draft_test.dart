import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/competition_gift.dart';
import 'package:arena/features_shared/admin/gift_prize_draft.dart';
import 'package:arena/features_shared/admin_result_gate.dart';
import 'package:flutter_test/flutter_test.dart';

Competition _comp({
  List<int> dist = const [],
  List<CompetitionGift> gifts = const [],
  double pool = 0,
}) =>
    Competition(
      id: 'c1',
      name: 'Coupe',
      game: GameType.efootball,
      format: TournamentFormat.singleElimination,
      startDate: DateTime.utc(2026, 8),
      prizeDistribution: dist,
      prizeGifts: gifts,
      prizePoolLocal: pool,
    );

void main() {
  group('GiftPrizesDraft', () {
    test('aucun lot par défaut', () {
      final d = GiftPrizesDraft();
      addTearDown(d.dispose);
      expect(d.giftRanks(4), isEmpty);
      expect(d.gifts(4), isEmpty);
      expect(d.error(4), isNull);
      expect(d.sponsorName, isNull);
    });

    test('un lot valide devient un CompetitionGift', () {
      final d = GiftPrizesDraft();
      addTearDown(d.dispose);
      final r1 = d.ranks[0]
        ..isGift = true
        ..photoUrl = 'https://cdn.test/a.png'
        ..cashAlternativeAllowed = true;
      r1.titleCtrl.text = '  Console  ';
      r1.valueCtrl.text = '300000';
      r1.cashAlternativeCtrl.text = '250000';
      expect(d.error(4), isNull);
      expect(d.giftRanks(4), {1});
      expect(
        d.gifts(4).single,
        const CompetitionGift(
          rank: 1,
          title: 'Console',
          photoUrl: 'https://cdn.test/a.png',
          estimatedValue: 300000,
          cashAlternative: 250000,
        ),
      );
    });

    test('titre manquant ou équivalent sans montant bloquent', () {
      final d = GiftPrizesDraft();
      addTearDown(d.dispose);
      d.ranks[1].isGift = true;
      expect(d.error(4), contains('place 2'));
      d.ranks[1].titleCtrl.text = 'Maillot';
      d.ranks[1].cashAlternativeAllowed = true;
      expect(d.error(4), contains('équivalent'));
      d.ranks[1].cashAlternativeCtrl.text = '10000';
      expect(d.error(4), isNull);
    });

    test('un lot au-delà du nombre de récompensés est ignoré', () {
      final d = GiftPrizesDraft();
      addTearDown(d.dispose);
      d.ranks[3].isGift = true; // place 4, titre vide
      expect(d.error(2), isNull);
      expect(d.gifts(2), isEmpty);
      expect(d.error(4), isNotNull);
    });

    test('loadFrom recharge lots et sponsor', () {
      final d = GiftPrizesDraft();
      addTearDown(d.dispose);
      d.loadFrom(
        _comp(
          dist: const [0, 5000],
          gifts: const [
            CompetitionGift(rank: 1, title: 'Casque', cashAlternative: 20000),
          ],
        ).copyWith(
          sponsorName: 'Sponsor',
          sponsorLogoUrl: 'https://x.test/l.png',
        ),
      );
      expect(d.ranks[0].isGift, isTrue);
      expect(d.ranks[0].titleCtrl.text, 'Casque');
      expect(d.ranks[0].cashAlternativeAllowed, isTrue);
      expect(d.ranks[0].cashAlternativeCtrl.text, '20000');
      expect(d.ranks[1].isGift, isFalse);
      expect(d.sponsorName, 'Sponsor');
      expect(d.sponsorLogoUrl, 'https://x.test/l.png');
    });
  });

  group('Competition et lots', () {
    test('un lot seul suffit à faire une compétition à prix', () {
      final c =
          _comp(gifts: const [CompetitionGift(rank: 1, title: 'Console')]);
      expect(c.hasGifts, isTrue);
      expect(c.hasPrize, isTrue);
      expect(competitionHasPrize(c), isTrue);
      expect(c.rewardedCount, 1);
    });

    test('mixte : places argent + places lot sans doublon', () {
      final c = _comp(
        dist: const [0, 20000, 10000],
        pool: 30000,
        gifts: const [
          CompetitionGift(rank: 3, title: 'Sac'),
          CompetitionGift(rank: 1, title: 'Console'),
        ],
      );
      expect(c.rewardedCount, 3);
      expect(c.mainGift?.title, 'Console');
      expect(c.giftForRank(3)?.title, 'Sac');
      expect(c.giftForRank(2), isNull);
    });

    test('sans lot ni montant : pas de prix', () {
      expect(_comp().hasPrize, isFalse);
    });

    test('fromJson lit prize_gifts et le sponsor', () {
      final c = Competition.fromJson({
        'id': 'c1',
        'name': 'Coupe',
        'game': 'efootball',
        'format': 'single_elimination',
        'start_date': '2026-08-01T10:00:00Z',
        'prize_gifts': [
          {'rank': 1, 'title': 'Console', 'cash_alternative': 250000},
        ],
        'sponsor_name': 'Boutique',
      });
      expect(c.mainGift?.cashAlternative, 250000);
      expect(c.mainGift?.allowsCashAlternative, isTrue);
      expect(c.sponsorName, 'Boutique');
    });
  });
}
