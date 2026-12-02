// Barème « compétitions gratuites avec récompense » : miroir Dart de la
// fonction SQL `free_credits_for_fee` (affichage du gain à l'inscription).

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gratuit → aucun crédit', () {
    expect(freeCreditsForFee(0), 0);
    expect(freeCreditsForFee(-10), 0);
  });

  test('+1 par tranche de 500 F', () {
    expect(freeCreditsForFee(1), 1);
    expect(freeCreditsForFee(500), 1);
    expect(freeCreditsForFee(501), 2);
    expect(freeCreditsForFee(1000), 2);
    expect(freeCreditsForFee(1001), 3);
    expect(freeCreditsForFee(1500), 3);
    expect(freeCreditsForFee(1501), 4);
    expect(freeCreditsForFee(2000), 4);
    expect(freeCreditsForFee(2001), 5);
  });

  test('réglages : lecture JSON avec valeurs par défaut', () {
    final s = FreeRewardCreditSettings.fromJson({'initial': 3, 'cap': 0});
    expect(s.initial, 3);
    expect(s.cap, 0);
    final d = FreeRewardCreditSettings.fromJson(const {});
    expect(d.initial, 5);
    expect(d.cap, 0);
  });
}
