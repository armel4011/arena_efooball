// Dialogue « Offrir à un ami » (compétitions gratuites avec récompense).

import 'package:arena/data/models/friendship.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/friends_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/profile/free_credits_gift_dialog.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _friend = Profile(id: 'f-1', username: 'kofi', countryCode: 'CM');
const _link = Friendship(
  id: 'l-1',
  requesterId: 'me',
  addresseeId: 'f-1',
  status: 'accepted',
);

Widget _wrap(List<(Friendship, Profile)> friends, {int balance = 3}) =>
    ProviderScope(
      overrides: [
        acceptedFriendsProvider.overrideWith((ref) => Stream.value(friends)),
      ],
      child: MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: FreeCreditsGiftDialog(balance: balance)),
      ),
    );

ArenaButton _offer(WidgetTester tester) => tester.widget<ArenaButton>(
      find.widgetWithText(ArenaButton, 'OFFRIR'),
    );

void main() {
  testWidgets('sans ami : message explicite', (tester) async {
    await tester.pumpWidget(_wrap(const []));
    await tester.pump();
    expect(
      find.text('Ajoute des amis pour pouvoir leur en offrir.'),
      findsOneWidget,
    );
    expect(_offer(tester).onPressed, isNull);
  });

  testWidgets('choisir un ami et un nombre (borné par le solde)',
      (tester) async {
    await tester.pumpWidget(_wrap(const [(_link, _friend)], balance: 2));
    await tester.pump();
    expect(find.text('kofi'), findsOneWidget);
    expect(_offer(tester).onPressed, isNull);

    await tester.tap(find.text('kofi'));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(_offer(tester).onPressed, isNotNull);

    expect(find.text('Nombre à offrir : 1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('Nombre à offrir : 2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text('Nombre à offrir : 2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(find.text('Nombre à offrir : 1'), findsOneWidget);
  });
}
