/// Filtre des liens ouverts hors de l'app (audit sécurité 2026-12-05).
///
/// Les URL de la bannière promo, de la vidéo tuto, des groupes WhatsApp et
/// des boutons « store » viennent de la base (saisies par un admin). Sans
/// filtre, une valeur `intent:`, `file:`, `javascript:` ou `tel:` serait
/// passée telle quelle au système. On n'accepte que `https` avec un hôte —
/// plus, pour les boutons store, les schémas des stores eux-mêmes.
library;

/// Schémas acceptés pour un lien web ordinaire.
const Set<String> kWebSchemes = {'https'};

/// Schémas acceptés pour un lien vers un store d'applications.
const Set<String> kStoreSchemes = {'https', 'market', 'itms-apps'};

/// [raw] analysé si son schéma est dans [allowed] (et, pour https, s'il a
/// un hôte), sinon `null`.
Uri? safeExternalUri(String? raw, {Set<String> allowed = kWebSchemes}) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (!allowed.contains(scheme)) return null;
  if (scheme == 'https' && uri.host.isEmpty) return null;
  return uri;
}
