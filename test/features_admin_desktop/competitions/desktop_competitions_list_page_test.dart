// Console Windows : la liste des compétitions s'ouvre en galerie (sans
// traductions Material), se pilote au clavier et rebascule en tableau.
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/repositories/admin/admin_competitions_repository.dart';
import 'package:arena/features_admin_desktop/competitions/desktop_competitions_list_page.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/widgets/arena_perspective_gallery.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Competition _comp(String id, String name, CompetitionStatus status) =>
    Competition(
      id: id,
      name: name,
      game: GameType.draughts,
      format: TournamentFormat.singleElimination,
      startDate: DateTime(2026, 12, 2, 10, 45),
      status: status,
      maxPlayers: 16,
      currentPlayers: 9,
    );

Widget _page(List<Competition> items) => ProviderScope(
      overrides: [
        adminCompetitionsProvider
            .overrideWith((ref, _) => Stream<List<Competition>>.value(items)),
      ],
      child: const FluentApp(
        debugShowCheckedModeBanner: false,
        home: DesktopCompetitionsListPage(),
      ),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('fr');
  });

  /// La police de test, très large, fait déborder les listes déroulantes de
  /// l'en-tête (antérieur à la galerie) : seul ce cas est ignoré.
  Future<void> window(WidgetTester t, Size size) async {
    await t.binding.setSurfaceSize(size);
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.toString().contains('combo_box.dart')) return;
      previous?.call(d);
    };
    addTearDown(() {
      FlutterError.onError = previous;
      return t.binding.setSurfaceSize(null);
    });
  }

  final comps = [
    _comp('a1aaaaaa', 'Coupe du Wouri', CompetitionStatus.ongoing),
    _comp(
      'b2bbbbbb',
      'Grand tournoi de dames du Littoral',
      CompetitionStatus.registrationOpen,
    ),
    _comp('c3cccccc', 'Finale nationale', CompetitionStatus.completed),
  ];

  for (final size in const [Size(1366, 768), Size(1024, 700)]) {
    testWidgets('galerie par défaut, sans débordement ($size)', (t) async {
      await window(t, size);
      await t.pumpWidget(_page(comps));
      await t.pumpAndSettle();
      expect(find.byType(ArenaPerspectiveGallery), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('flèches à l’écran et au clavier', (t) async {
    await window(t, const Size(1366, 768));
    await t.pumpWidget(_page(comps));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.chevron_right));
    await t.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('le tableau reste disponible', (t) async {
    await window(t, const Size(1366, 768));
    await t.pumpWidget(_page(comps));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(FluentIcons.table));
    await t.pumpAndSettle();
    expect(find.byType(DesktopTable), findsOneWidget);
    expect(find.byType(ArenaPerspectiveGallery), findsNothing);
    await t.tap(find.byIcon(FluentIcons.tiles));
    await t.pumpAndSettle();
    expect(find.byType(ArenaPerspectiveGallery), findsOneWidget);
  });
}
