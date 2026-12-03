-- ════════════════════════════════════════════════════════════════════
-- ARENA — Version des CGU et pays proposés, alignés sur l'app
-- ════════════════════════════════════════════════════════════════════
-- cgu_version : même valeur que kCguVersion côté app (lib/core/legal/
-- legal_docs.dart). Un joueur dont profiles.cgu_version_accepted diffère
-- est renvoyé vers l'acceptation des nouvelles conditions.
-- supported_countries : les 17 pays de kSupportedCountries
-- (lib/core/utils/supported_countries.dart).
-- ════════════════════════════════════════════════════════════════════

update public.app_config
set value = to_jsonb('2026-12-03'::text)
where key = 'cgu_version';

update public.app_config
set value = '["CM","GA","TD","CF","CG","GQ","SN","CI","BJ","BF","ML","NE","TG","GW","GN","CD","MG"]'::jsonb
where key = 'supported_countries';
