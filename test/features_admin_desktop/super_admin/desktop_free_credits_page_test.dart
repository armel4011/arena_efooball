// Console Windows : réglage du plafond des compétitions gratuites.

import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_free_credits_page.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features_admin/super_admin_free_credits_settings_test.dart'
    show FakeFreeCreditsRepo;

void main() {
  testWidgets('modifie le plafond puis enregistre', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = FakeFreeCreditsRepo(
      const FreeRewardCreditSettings(initial: 5, cap: 20),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          freeRewardCreditsRepositoryProvider.overrideWithValue(repo),
        ],
        child: const FluentApp(home: DesktopFreeCreditsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('20'), findsOneWidget);
    await tester.tap(find.byIcon(FluentIcons.remove).first);
    await tester.pump();
    expect(find.text('19'), findsOneWidget);

    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(repo.saved, [(5, 19)]);
    expect(find.text('Réglages enregistrés.'), findsOneWidget);

    await tester.tap(find.byType(ToggleSwitch));
    await tester.pump();
    expect(find.text('19'), findsNothing);
    // Laisse s'éteindre les minuteries Fluent (survol / animations).
    await tester.pump(const Duration(seconds: 5));
  });
}
