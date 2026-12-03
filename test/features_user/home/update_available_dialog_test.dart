// Mise à jour obligatoire : le dialogue ne se ferme ni par Retour ni par
// « Plus tard » (absent) ; facultative : « Plus tard » ferme.
import 'package:arena/data/repositories/app_update_repository.dart';
import 'package:arena/features_user/home/update_available_dialog.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UpdateStatus _status({required bool mandatory}) => UpdateStatus(
      config: const AppReleaseConfig(
        latestVersion: '1.0.16',
        apkUrl: 'https://arena237.com/downloads/arena.apk',
      ),
      currentVersion: '1.0.15',
      mandatory: mandatory,
    );

Widget _app(UpdateStatus s) => MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => UpdateAvailableDialog.show(context, s),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    );

void main() {
  testWidgets('obligatoire : Retour ne ferme pas', (t) async {
    await t.pumpWidget(_app(_status(mandatory: true)));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.byType(UpdateAvailableDialog), findsOneWidget);
    expect(find.text('Plus tard'), findsNothing);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(UpdateAvailableDialog), findsOneWidget);
  });

  testWidgets('facultative : Plus tard ferme', (t) async {
    await t.pumpWidget(_app(_status(mandatory: false)));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plus tard'));
    await t.pumpAndSettle();
    expect(find.byType(UpdateAvailableDialog), findsNothing);
  });
}
