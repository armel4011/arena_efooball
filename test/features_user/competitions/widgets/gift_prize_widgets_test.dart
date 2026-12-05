import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/competition_gift.dart';
import 'package:arena/features_user/competitions/widgets/competition_list_card.dart';
import 'package:arena/features_user/competitions/widgets/gift_prize_widgets.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Competition _gifted({String? sponsor}) => Competition(
      id: 'g-1',
      name: 'Coupe Console',
      game: GameType.efootball,
      format: TournamentFormat.singleElimination,
      startDate: DateTime(2026, 12, 20, 18),
      status: CompetitionStatus.registrationOpen,
      maxPlayers: 32,
      prizeDistribution: const [0, 0, 15000],
      prizePoolLocal: 15000,
      prizeGifts: const [
        CompetitionGift(
          rank: 1,
          title: 'Console de jeu',
          description: 'Neuve, deux manettes.',
          cashAlternative: 250000,
        ),
        CompetitionGift(rank: 2, title: 'Maillot officiel'),
      ],
      sponsorName: sponsor,
    );

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('fr');
  });

  Future<void> size(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('carte de liste : variante « lot à gagner »', (tester) async {
    await size(tester);
    await tester.pumpWidget(
      _host(
        CompetitionListCard(
          competition: _gifted(sponsor: 'Boutique Test'),
          isRegistered: false,
          hasPendingPayment: false,
          onTap: () {},
          onRegister: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('🎁 LOT À GAGNER'), findsOneWidget);
    expect(find.text('CONSOLE DE JEU'), findsOneWidget);
    expect(find.textContaining(RegExp('250.000 XAF')), findsOneWidget);
    expect(find.textContaining('Maillot officiel'), findsOneWidget);
    expect(find.textContaining(RegExp('15.000 XAF')), findsOneWidget);
    expect(find.text('BOUTIQUE TEST'), findsOneWidget);
  });

  testWidgets('panneau du détail : écrin, lots secondaires, sans sponsor',
      (tester) async {
    await size(tester);
    await tester.pumpWidget(
      _host(GiftPrizesPanel(competition: _gifted())),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Nom du lot principal une seule fois (posé sur l'écrin).
    expect(find.text('CONSOLE DE JEU'), findsOneWidget);
    expect(find.text('MAILLOT OFFICIEL'), findsOneWidget);
    expect(find.text('Neuve, deux manettes.'), findsOneWidget);
    expect(find.byType(SponsorLine), findsNothing);
  });
}
