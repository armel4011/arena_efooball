/// Textes légaux d'ARENA : version en vigueur et adresses des pages du site.
///
/// Changer [kCguVersion] quand les conditions ou la politique de
/// confidentialité changent : chaque joueur devra les accepter à nouveau
/// (redirection vers la page d'acceptation) avant de continuer.
const String kCguVersion = '2026-12-05.2';

final RegExp _cguVersionPattern = RegExp(r'^(\d{4}-\d{2}-\d{2})(?:\.(\d+))?$');

/// `true` si la version [accepted] couvre [required] : même version ou plus
/// récente. Les versions sont des dates `AAAA-MM-JJ`, avec un indice de
/// révision facultatif (`2026-12-05.2`).
///
/// Une égalité stricte ne suffit pas : l'APK et la version web ne sont pas
/// mises à jour au même moment. Avec `!=`, chacune réécrivait sa propre
/// version et l'autre redemandait les CGU à chaque connexion. Une version
/// illisible (anciens formats comme `v1.0`) est traitée comme périmée.
bool cguVersionCovers(String? accepted, String required) {
  if (accepted == null) return false;
  final a = _cguVersionPattern.firstMatch(accepted.trim());
  final r = _cguVersionPattern.firstMatch(required.trim());
  if (a == null || r == null) return false;
  final byDate = a.group(1)!.compareTo(r.group(1)!);
  if (byDate != 0) return byDate > 0;
  final aRev = int.parse(a.group(2) ?? '0');
  final rRev = int.parse(r.group(2) ?? '0');
  return aRev >= rRev;
}

abstract final class LegalUrls {
  static const terms = 'https://arena237.com/conditions/';
  static const privacy = 'https://arena237.com/confidentialite/';
  static const rules = 'https://arena237.com/reglement/';
  static const refunds = 'https://arena237.com/remboursement/';
  static const legalNotice = 'https://arena237.com/mentions-legales/';
}
