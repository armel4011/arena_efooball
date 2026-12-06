import 'package:arena/core/legal/legal_docs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cguVersionCovers', () {
    test('même version ou plus récente : couverte', () {
      expect(cguVersionCovers('2026-12-05', '2026-12-05'), isTrue);
      expect(cguVersionCovers('2026-12-05.2', '2026-12-05'), isTrue);
      expect(cguVersionCovers('2026-12-05.2', '2026-12-03'), isTrue);
      expect(cguVersionCovers('2026-12-05.10', '2026-12-05.2'), isTrue);
    });

    test('version plus ancienne : à réaccepter', () {
      expect(cguVersionCovers('2026-12-03', '2026-12-05'), isFalse);
      expect(cguVersionCovers('2026-12-05', '2026-12-05.2'), isFalse);
      expect(cguVersionCovers('2026-05-01', kCguVersion), isFalse);
    });

    test('absente ou illisible : à réaccepter', () {
      expect(cguVersionCovers(null, kCguVersion), isFalse);
      expect(cguVersionCovers('v1.0', kCguVersion), isFalse);
      expect(cguVersionCovers('', kCguVersion), isFalse);
    });
  });
}
