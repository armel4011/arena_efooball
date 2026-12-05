import 'package:arena/core/utils/safe_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('safeExternalUri', () {
    test('accepte https avec hôte', () {
      expect(
        safeExternalUri(' https://chat.whatsapp.com/ABC ')?.host,
        'chat.whatsapp.com',
      );
    });

    test('refuse http, intent, file, javascript, tel et https sans hôte', () {
      for (final raw in [
        'http://arena237.com',
        'intent://scan/#Intent;scheme=zxing;end',
        'file:///data/data/x',
        'javascript:alert(1)',
        'tel:+237600000000',
        'https:///chemin',
        'pas une url',
        '',
        null,
      ]) {
        expect(safeExternalUri(raw), isNull, reason: '$raw');
      }
    });

    test('schémas store acceptés seulement si demandés', () {
      const market = 'market://details?id=com.konami.pes2019';
      expect(safeExternalUri(market), isNull);
      expect(safeExternalUri(market, allowed: kStoreSchemes), isNotNull);
    });
  });
}
