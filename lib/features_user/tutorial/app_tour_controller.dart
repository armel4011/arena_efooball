import 'package:arena/data/models/profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Drapeau serveur (`user_onboarding_seen`) de la visite guidée : une seule
/// proposition automatique par compte, quel que soit l'appareil.
const kAppTourSeenFlag = 'app_tour_v1';

/// Au-delà de cet âge de compte, la visite n'est plus proposée
/// automatiquement : elle vise les nouveaux joueurs. Elle reste disponible
/// depuis les réglages.
const kAppTourMaxAccountAge = Duration(days: 30);

/// Demande de (re)lancer la visite guidée, posée depuis les réglages ou la
/// page « Comment ça marche » et consommée par l'écran principal.
final appTourRequestProvider = StateProvider<bool>((_) => false);

/// Vrai si la visite doit être proposée automatiquement à ce compte : compte
/// récent (ou date de création inconnue).
bool isAppTourEligible(Profile profile, {DateTime? now}) {
  final created = profile.createdAt;
  if (created == null) return true;
  return (now ?? DateTime.now()).difference(created) <= kAppTourMaxAccountAge;
}
