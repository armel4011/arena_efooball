import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:arena/features_shared/admin/gift_claim_admin.dart';
import 'package:flutter_test/flutter_test.dart';

GiftClaim _claim(
  String id,
  String status, {
  int deadlineDays = 7,
  Map<String, dynamic> extra = const {},
}) =>
    GiftClaim.fromJson({
      'id': id,
      'competition_id': 'c1',
      'user_id': 'u1',
      'rank': 1,
      'gift': {'title': 'Maillot', 'estimated_value': 30000},
      'currency': 'XAF',
      'country_code': 'CM',
      'status': status,
      'deadline_at': DateTime.utc(2026, 12, 1)
          .add(Duration(days: deadlineDays))
          .toIso8601String(),
      'created_at': '2026-12-01T00:00:00Z',
      ...extra,
    });

void main() {
  test('fromJson : statut, rang repris dans le lot, jointures', () {
    final c = _claim('a', 'delivery_requested', extra: {
      'competitions': {'name': 'Coupe'},
      'profiles': {'username': 'paul'},
      'delivery_city': 'Douala',
      'delivery_address': 'Rue 12',
    });
    expect(c.status, GiftClaimStatus.deliveryRequested);
    expect(c.gift.rank, 1);
    expect(c.gift.title, 'Maillot');
    expect(c.competitionName, 'Coupe');
    expect(c.winnerUsername, 'paul');
    expect(c.hasAddress, isTrue);
    expect(c.canEditAddress, isTrue);
  });

  test('statut inconnu → en attente du gagnant', () {
    expect(GiftClaimStatus.fromDb('???'), GiftClaimStatus.awaitingWinner);
  });

  test('isOpenAt dépend de l\'échéance', () {
    final c = _claim('a', 'awaiting_winner');
    expect(c.isOpenAt(DateTime.utc(2026, 12, 2)), isTrue);
    expect(c.isOpenAt(DateTime.utc(2026, 12, 9)), isFalse);
  });

  test('actions admin par statut (miroir du serveur)', () {
    expect(giftClaimActionsFor(GiftClaimStatus.deliveryRequested), [
      GiftClaimAdminAction.ship,
      GiftClaimAdminAction.deliver,
      GiftClaimAdminAction.cancel,
    ]);
    expect(giftClaimActionsFor(GiftClaimStatus.shipped),
        [GiftClaimAdminAction.deliver]);
    expect(giftClaimActionsFor(GiftClaimStatus.delivered), isEmpty);
    expect(giftClaimActionsFor(GiftClaimStatus.cashChosen), isEmpty);
    expect(
      giftClaimActionsFor(GiftClaimStatus.expired),
      contains(GiftClaimAdminAction.extend),
    );
  });

  test('prolongation : 1 à 60 jours', () {
    expect(parseGiftExtraDays('7'), 7);
    expect(parseGiftExtraDays('0'), isNull);
    expect(parseGiftExtraDays('61'), isNull);
    expect(parseGiftExtraDays('abc'), isNull);
  });

  test('file à traiter : adresses d\'abord, terminés exclus', () {
    final list = giftClaimsTodo([
      _claim('wait-late', 'awaiting_winner', deadlineDays: 10),
      _claim('done', 'delivered'),
      _claim('cash', 'cash_chosen'),
      _claim('wait-soon', 'awaiting_winner', deadlineDays: 2),
      _claim('ship', 'delivery_requested'),
      _claim('exp', 'expired'),
    ]);
    expect(
      [for (final c in list) c.id],
      ['ship', 'wait-soon', 'wait-late', 'exp'],
    );
  });

  test('texte pour le livreur', () {
    final c = _claim('a', 'delivery_requested', extra: {
      'recipient_name': 'Paul',
      'recipient_phone': '+237 699',
      'delivery_city': 'Douala',
      'delivery_address': 'Rue 12',
    });
    expect(giftClaimShippingText(c), 'Maillot\nPaul\n+237 699\nDouala, Rue 12');
  });
}
