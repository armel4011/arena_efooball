import 'package:arena/features_user/auth/widgets/birth_date_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 3);

  test('18 ans révolus : la veille de l’anniversaire ne suffit pas', () {
    expect(isAdult(DateTime(2008, 12, 3), now: today), isTrue);
    expect(isAdult(DateTime(2008, 12, 4), now: today), isFalse);
    expect(isAdult(DateTime(1990, 1, 1), now: today), isTrue);
    expect(isAdult(null, now: today), isFalse);
  });

  test('format SQL AAAA-MM-JJ', () {
    expect(birthDateToSql(DateTime(2001, 3, 9)), '2001-03-09');
  });
}
