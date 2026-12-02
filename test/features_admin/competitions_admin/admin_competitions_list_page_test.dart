// Liste admin des tournois : galerie en perspective, sans débordement sur
// un écran de téléphone.
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/admin/admin_competitions_repository.dart';
import 'package:arena/features_admin/competitions_admin/admin_competitions_list_page.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_perspective_gallery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Competition _comp(String id, String name, CompetitionStatus status) =>
    Competition(
      id: id,
      name: name,
      game: GameType.efootball,
      format: TournamentFormat.singleElimination,
      startDate: DateTime(2026, 12, 2, 10),
      status: status,
      maxPlayers: 16,
      currentPlayers: 4,
    );

Widget _page(List<Competition> items, {Profile? profile}) => ProviderScope(
      overrides: [
        adminCompetitionsProvider
            .overrideWith((ref, _) => Stream<List<Competition>>.value(items)),
        currentProfileProvider
            .overrideWith((ref) => Stream<Profile?>.value(profile)),
      ],
      child: const MaterialApp(home: AdminCompetitionsListPage()),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('fr');
  });

  Future<void> phone(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(393, 851));
    addTearDown(() => t.binding.setSurfaceSize(null));
  }

  final comps = [
    _comp('a1aaaaaa', 'Coupe du Wouri', CompetitionStatus.ongoing),
    _comp('b2bbbbbb', 'Ligue de Douala', CompetitionStatus.registrationOpen),
    _comp('c3cccccc', 'Finale nationale', CompetitionStatus.completed),
  ];

  testWidgets('les tournois défilent en galerie, une carte à la fois',
      (t) async {
    await phone(t);
    await t.pumpWidget(_page(comps));
    await t.pumpAndSettle();
    expect(find.byType(ArenaPerspectiveGallery), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    await t.tap(find.byIcon(Icons.chevron_right));
    await t.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('changer de filtre repart de la première carte', (t) async {
    await phone(t);
    await t.pumpWidget(_page(comps));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.chevron_right));
    await t.pumpAndSettle();
    await t.tap(find.text('Dames'));
    await t.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('liste vide : message, pas de galerie', (t) async {
    await phone(t);
    await t.pumpWidget(_page(const []));
    await t.pumpAndSettle();
    expect(find.text('Aucune compétition pour ce filtre.'), findsOneWidget);
    expect(find.byType(ArenaPerspectiveGallery), findsNothing);
  });
}
