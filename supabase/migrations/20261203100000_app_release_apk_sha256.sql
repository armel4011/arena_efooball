-- ════════════════════════════════════════════════════════════════════
-- ARENA — Empreinte de l'APK de mise à jour
-- ════════════════════════════════════════════════════════════════════
-- L'app ne lance l'installation in-app QUE si le fichier téléchargé a
-- exactement cette empreinte SHA-256 (64 caractères hexadécimaux en
-- minuscules). Sans empreinte publiée, elle renvoie vers le navigateur.
-- `latest_build` n'est plus informatif : l'app compare la séquence de build
-- (versionCode modulo 1000, le millier distinguant le type d'APK).
-- ════════════════════════════════════════════════════════════════════

alter table public.app_release_config
  add column if not exists apk_sha256 text;

alter table public.app_release_config
  drop constraint if exists app_release_config_apk_sha256_format;
alter table public.app_release_config
  add constraint app_release_config_apk_sha256_format
  check (apk_sha256 is null or apk_sha256 ~ '^[0-9a-f]{64}$');

comment on column public.app_release_config.apk_sha256 is
  'SHA-256 (hex minuscules) de l''APK publié ; requis pour l''installation in-app.';
comment on column public.app_release_config.latest_build is
  'versionCode publié ; l''app compare versionCode % 1000 (le millier = type d''APK).';
