import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// `true` si le serveur a refusé un nul sans vainqueur en élimination directe
/// (SQLSTATE `AR001`, cf. migration `20261201120000_tournament_blockers`).
///
/// La règle vit côté serveur : `groupId == null` ne suffit pas à reconnaître un
/// match à élimination (un round-robin généré par l'admin n'a pas de poule).
bool isKnockoutDrawRefusal(Object error) =>
    error is PostgrestException && error.code == 'AR001';

/// Message affiché quand l'envoi d'un score échoue.
String scoreSubmitErrorText(AppLocalizations l10n, Object error) =>
    isKnockoutDrawRefusal(error)
        ? l10n.scoreKnockoutDrawError
        : '${l10n.scoreFlowSubmitError}$error';
