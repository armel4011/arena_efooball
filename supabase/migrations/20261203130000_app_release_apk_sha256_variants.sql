-- ════════════════════════════════════════════════════════════════════
-- ARENA — Empreintes des APK par architecture
-- ════════════════════════════════════════════════════════════════════
-- Le site publie l'universel et deux APK par architecture (« ancien »
-- 32 bits, « moderne » 64 bits). Leurs numéros de build valent celui de
-- l'universel + 1000 / + 2000 : un téléphone ne peut se mettre à jour
-- qu'avec SA variante. L'app télécharge donc la variante qui correspond
-- et vérifie l'empreinte publiée ici.
-- ════════════════════════════════════════════════════════════════════

alter table public.app_release_config
  add column if not exists apk_sha256_ancien text,
  add column if not exists apk_sha256_moderne text;

alter table public.app_release_config
  drop constraint if exists app_release_config_apk_sha256_ancien_format,
  drop constraint if exists app_release_config_apk_sha256_moderne_format;
alter table public.app_release_config
  add constraint app_release_config_apk_sha256_ancien_format
    check (apk_sha256_ancien is null or apk_sha256_ancien ~ '^[0-9a-f]{64}$'),
  add constraint app_release_config_apk_sha256_moderne_format
    check (apk_sha256_moderne is null or apk_sha256_moderne ~ '^[0-9a-f]{64}$');

comment on column public.app_release_config.apk_sha256_ancien is
  'SHA-256 de arena-android-ancien.apk (armeabi-v7a, build universel + 1000).';
comment on column public.app_release_config.apk_sha256_moderne is
  'SHA-256 de arena-android-moderne.apk (arm64-v8a, build universel + 2000).';
