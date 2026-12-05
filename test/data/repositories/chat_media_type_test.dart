import 'package:arena/data/repositories/chat_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('chatMediaContentType', () {
    test("type déduit de l'extension, insensible à la casse", () {
      expect(chatMediaContentType('/x/IMG_01.JPG', 'image'), 'image/jpeg');
      expect(
        chatMediaContentType(r'C:\dl\clip.mov', 'video'),
        'video/quicktime',
      );
      expect(chatMediaContentType('/x/voix.m4a', 'audio'), 'audio/mp4');
    });

    test('refuse les formats hors liste et les incohérences de type', () {
      expect(chatMediaContentType('/x/page.html', 'image'), isNull);
      expect(chatMediaContentType('/x/image.svg', 'image'), isNull);
      expect(chatMediaContentType('/x/clip.mp4', 'image'), isNull);
      expect(chatMediaContentType('/x/sansextension', 'image'), isNull);
      expect(chatMediaContentType('/x/.png', 'image'), isNull);
    });
  });
}
