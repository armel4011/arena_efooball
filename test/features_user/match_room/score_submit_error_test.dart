import 'package:arena/features_user/match_room/score_submit_error.dart';
import 'package:arena/l10n/generated/app_localizations_fr.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  final l10n = AppLocalizationsFr();

  test('AR001 → consigne tirs au but, sans détail technique', () {
    const e = PostgrestException(message: 'brut serveur', code: 'AR001');
    expect(scoreSubmitErrorText(l10n, e), l10n.scoreKnockoutDrawError);
  });

  test('autre erreur → message générique inchangé', () {
    const e = PostgrestException(message: 'x', code: '42501');
    expect(
      scoreSubmitErrorText(l10n, e),
      startsWith(l10n.scoreFlowSubmitError),
    );
    expect(isKnockoutDrawRefusal(Exception('réseau')), isFalse);
  });
}
