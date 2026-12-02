// Rendu des écrans admin restylés ULTRA+ avec des données réalistes :
// chaque écran se construit sans erreur ni débordement sur un téléphone.
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/invitation_code.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/models/tutorial_video.dart';
import 'package:arena/data/models/user_role.dart';
import 'package:arena/data/repositories/admin/admin_invitations_repository.dart';
import 'package:arena/data/repositories/admin/admin_kpis_repository.dart';
import 'package:arena/data/repositories/admin/admin_users_repository.dart';
import 'package:arena/data/repositories/admin/super_admin_dashboard_repository.dart';
import 'package:arena/data/repositories/tutorial_video_repository.dart';
import 'package:arena/features_admin/dashboard/admin_dashboard_page.dart';
import 'package:arena/features_admin/super_admin/super_admin_dashboard.dart';
import 'package:arena/features_admin/super_admin/super_admin_invitations.dart';
import 'package:arena/features_admin/super_admin/super_admin_tutorial_video.dart';
import 'package:arena/features_admin/super_admin/super_admin_users.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

const _superAdmin = Profile(
  id: 'super-1',
  username: 'chef',
  email: 'chef@arena.app',
  countryCode: 'CM',
  role: UserRole.superAdmin,
  totpEnabled: true,
);

const _player = Profile(
  id: 'player-1',
  username: 'wouri_king',
  email: 'joueur@arena.app',
  countryCode: 'CM',
);

Widget _app(Widget page, List<Override> overrides) => ProviderScope(
      overrides: [
        currentProfileProvider
            .overrideWith((ref) => Stream<Profile?>.value(_superAdmin)),
        currentSessionProvider.overrideWithValue(null),
        ...overrides,
      ],
      child: MaterialApp.router(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [GoRoute(path: '/', builder: (_, __) => page)],
        ),
      ),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('fr');
  });

  Future<void> render(
    WidgetTester t,
    Widget page,
    List<Override> overrides,
  ) async {
    await t.binding.setSurfaceSize(const Size(393, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(_app(page, overrides));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  }

  testWidgets('tableau de bord admin', (t) async {
    await render(t, const AdminDashboardPage(), [
      adminKpisProvider.overrideWith(
        (ref) async => AdminKpis(
          activeCompetitions: 4,
          liveMatches: 2,
          openDisputes: 1,
          pendingPayouts: 3,
          pendingPayoutsAmountLocal: 15000,
        ),
      ),
    ]);
    expect(find.byType(AdminDashboardPage), findsOneWidget);
  });

  testWidgets('tableau de bord super-admin', (t) async {
    await render(t, const SuperAdminDashboard(), [
      superAdminKpisProvider.overrideWith(
        (ref) async => SuperAdminKpis.fromJson(const {
          'total_users': 220,
          'active_30d': 120,
          'active_24h': 30,
          'total_competitions': 18,
          'ongoing_competitions': 2,
          'total_revenue_xaf': 250000,
        }),
      ),
      superAdminMonthlyRevenueProvider.overrideWith(
        (ref) async => [
          for (var m = 1; m <= 6; m++)
            MonthlyRevenue(
              month: DateTime(2026, m),
              revenueXaf: m * 10000,
              marginXaf: m * 2000,
            ),
        ],
      ),
      superAdminMonthlySignupsProvider.overrideWith(
        (ref) async => [
          for (var m = 1; m <= 6; m++)
            MonthlyCount(month: DateTime(2026, m), count: m * 7),
        ],
      ),
      superAdminTopPlayersProvider.overrideWith(
        (ref) async => const [
          TopPlayerEntry(
            id: 'p1',
            username: 'wouri_king',
            countryCode: 'CM',
            avatarColor: '#4C7AFF',
            wins: 12,
            totalEarningsXaf: 45000,
          ),
        ],
      ),
      superAdminCountryBreakdownProvider.overrideWith(
        (ref) async => const [
          CountryShare(countryCode: 'CM', userCount: 180, ratio: 0.8),
          CountryShare(countryCode: 'GA', userCount: 40, ratio: 0.2),
        ],
      ),
      gameInterestStatsProvider.overrideWith(
        (ref) async => const GameInterestStats(
          respondents: 90,
          counts: {GameType.efootball: 60, GameType.draughts: 30},
        ),
      ),
    ]);
    expect(find.byType(SuperAdminDashboard), findsOneWidget);
  });

  testWidgets('codes d’invitation', (t) async {
    await render(t, const SuperAdminInvitations(), [
      adminInvitationsProvider.overrideWith(
        (ref) => Stream.value([
          InvitationCode(
            id: 'i1',
            code: 'ARENA-7K2P',
            expiresAt: DateTime(2026, 12, 31),
          ),
          InvitationCode(
            id: 'i2',
            code: 'ARENA-Q9ZT',
            role: UserRole.collector,
            usesCount: 1,
            usedAt: DateTime(2026, 11, 20),
          ),
        ]),
      ),
    ]);
    expect(find.byType(SuperAdminInvitations), findsOneWidget);
  });

  testWidgets('vidéos tutoriels', (t) async {
    await render(t, const SuperAdminTutorialVideo(), [
      allTutorialBannersProvider.overrideWith(
        (ref) => Stream.value(const [
          TutorialVideo(
            id: 'v1',
            title: 'Comment s’inscrire',
            videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
          ),
          TutorialVideo(
            id: 'v2',
            title: 'Partager le code de salle',
            videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
            isActive: false,
            targetPage: TutorialPage.matchLocked,
            game: 'efootball',
          ),
        ]),
      ),
    ]);
    expect(find.text('Comment s’inscrire'), findsOneWidget);
  });

  testWidgets('utilisateurs', (t) async {
    await render(t, const SuperAdminUsers(), [
      adminUsersProvider.overrideWith((ref, _) async => const [_player]),
      filterableCompetitionsProvider.overrideWith((ref) async => const []),
    ]);
    expect(find.textContaining('wouri_king'), findsWidgets);
  });
}
