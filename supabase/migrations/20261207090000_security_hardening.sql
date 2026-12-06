-- ════════════════════════════════════════════════════════════════════
-- Durcissement sécurité avant lancement (audit 2026-12-05)
-- ════════════════════════════════════════════════════════════════════
-- 1. Profils : colonnes d'identité figées (parrainage, appareil, e-mail,
--    anonymisation) ; date de naissance posée une seule fois et 18+ vérifié
--    côté serveur ; e-mail du profil = e-mail du compte à l'inscription.
-- 2. Double authentification admin vérifiée PAR LE SERVEUR : la session
--    validée par TOTP est enregistrée (profiles.totp_session_id, écrite par
--    les Edge Functions TOTP). Quand `app_config.admin_2fa_enforced` = true,
--    is_admin()/is_super_admin() exigent que le JWT courant porte cette
--    session. Défaut false : rien ne change tant que le drapeau n'est pas
--    activé (après déploiement des EF et reconnexion des admins).
-- 3. Journal : table security_events (service seulement), traces
--    automatiques dans admin_audit_log (rôles, bans, paiements, versements,
--    résultats de match modifiés par un admin), journal non modifiable.
-- 4. Limitation de débit des Edge Functions (edge_rate_hit).
-- 5. Petites fermetures : fonctions appelables par anon, lecture du
--    périmètre d'un autre admin, search_path, remplacement des preuves de
--    paiement une fois le paiement traité.
-- Retour arrière du point 2 : update app_config set value='false'
--   where key='admin_2fa_enforced';
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Profils : identité figée ─────────────────────────────────────
create or replace function public.guard_profiles_identity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_jwt_email text;
  v_adult_limit date := (current_date - interval '18 years')::date;
begin
  -- Service, cron et fonctions SECURITY DEFINER : non concernés.
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    v_jwt_email := nullif(btrim(auth.jwt() ->> 'email'), '');
    if v_jwt_email is not null then
      new.email := v_jwt_email;
    end if;
    new.anonymized_at := null;
    if new.birth_date is not null and new.birth_date > v_adult_limit then
      raise exception 'Inscription réservée aux personnes majeures (18 ans ou plus).'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if public.is_super_admin() then
    return new;
  end if;

  if new.referred_by   is distinct from old.referred_by
     or new.referral_code is distinct from old.referral_code
     or new.device_id     is distinct from old.device_id
     or new.email         is distinct from old.email
     or new.anonymized_at is distinct from old.anonymized_at
  then
    raise exception 'Modification interdite : champ d''identité protégé'
      using errcode = '42501';
  end if;

  if new.birth_date is distinct from old.birth_date then
    if old.birth_date is not null then
      raise exception 'Modification interdite : date de naissance déjà renseignée'
        using errcode = '42501';
    end if;
    if new.birth_date is not null and new.birth_date > v_adult_limit then
      raise exception 'ARENA est réservée aux personnes majeures (18 ans ou plus).'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_guard_profiles_identity on public.profiles;
create trigger trg_guard_profiles_identity
  before insert or update on public.profiles
  for each row execute function public.guard_profiles_identity();

-- ─── 2. 2FA admin vérifiée côté serveur ──────────────────────────────
alter table public.profiles
  add column if not exists totp_session_id uuid;

comment on column public.profiles.totp_session_id is
  'Session Supabase (claim session_id du JWT) validée par TOTP. Écrite '
  'uniquement par les Edge Functions TOTP (service). Jamais lisible client.';

-- Pas de droit de lecture/écriture client sur la nouvelle colonne.
revoke all (totp_session_id) on public.profiles from anon, authenticated;

create or replace function public.guard_profiles_totp()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon')
     and (new.totp_secret is distinct from old.totp_secret
          or new.totp_enabled is distinct from old.totp_enabled
          or new.backup_codes is distinct from old.backup_codes
          or new.last_totp_step is distinct from old.last_totp_step
          or new.totp_session_id is distinct from old.totp_session_id)
  then
    raise exception 'Modification interdite : double authentification reservee au service'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

insert into public.app_config (key, value, description)
values (
  'admin_2fa_enforced',
  'false'::jsonb,
  'Si true, les droits admin (is_admin/is_super_admin) exigent que la session '
  'courante ait été validée par TOTP (profiles.totp_session_id). Activer '
  'APRÈS déploiement des Edge Functions TOTP et reconnexion des admins.'
)
on conflict (key) do nothing;

create or replace function public._admin_session_ok(p_totp_session uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    not coalesce(
      (select (value #>> '{}')::boolean
         from public.app_config where key = 'admin_2fa_enforced'),
      false)
    or (
      p_totp_session is not null
      and p_totp_session::text = nullif(auth.jwt() ->> 'session_id', '')
    );
$$;

revoke execute on function public._admin_session_ok(uuid) from public, anon, authenticated;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role in ('admin', 'super_admin')
      and is_active = true and deleted_at is null
      and public._admin_session_ok(totp_session_id)
  );
$$;

create or replace function public.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'super_admin'
      and is_active = true and deleted_at is null
      and public._admin_session_ok(totp_session_id)
  );
$$;

-- Les fonctions qui testaient le rôle à la main passent par is_super_admin()
-- (compte actif, non supprimé, et 2FA quand elle est imposée).
create or replace function public._require_super_admin()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Forbidden: super_admin role required'
      using errcode = '42501';
  end if;
end;
$$;

create or replace function public.admin_run_cleanup_deleted_accounts()
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_super_admin() then
    raise exception 'forbidden_role';
  end if;
  perform net.http_post(
    url := 'https://mamfuexzadeejtjrtzrq.supabase.co/functions/v1/cleanup-deleted-accounts',
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || coalesce(public._webhook_secret(), '')
    ),
    timeout_milliseconds := 30000
  );
end;
$$;

create or replace function public.admin_run_cleanup_streams()
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_super_admin() then
    raise exception 'forbidden_role';
  end if;
  perform net.http_post(
    url := 'https://mamfuexzadeejtjrtzrq.supabase.co/functions/v1/cleanup-streams',
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || coalesce(public._webhook_secret(), '')
    ),
    timeout_milliseconds := 30000
  );
end;
$$;

create or replace function public.recalculate_all_player_stats()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_player_id uuid;
  v_count int := 0;
begin
  if not public.is_super_admin() then
    raise exception 'forbidden_role';
  end if;
  for v_player_id in
    select distinct id from (
      select player1_id as id from public.matches where status = 'completed'
      union
      select player2_id as id from public.matches where status = 'completed'
    ) t where id is not null
  loop
    perform public.recalculate_player_stats(v_player_id);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- ─── 3. Journal de sécurité ──────────────────────────────────────────
create table if not exists public.security_events (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  event_type  text not null check (char_length(event_type) between 1 and 80),
  severity    text not null default 'warning'
              check (severity in ('info', 'warning', 'critical')),
  user_id     uuid,
  ip_address  text check (ip_address is null or char_length(ip_address) <= 64),
  source      text check (source is null or char_length(source) <= 80),
  details     jsonb not null default '{}'::jsonb
);

create index if not exists security_events_created_idx
  on public.security_events (created_at desc);
create index if not exists security_events_type_idx
  on public.security_events (event_type, created_at desc);

alter table public.security_events enable row level security;
revoke all on public.security_events from anon, authenticated;
grant select on public.security_events to authenticated;

drop policy if exists security_events_super_admin_read on public.security_events;
create policy security_events_super_admin_read on public.security_events
  for select to authenticated
  using ((select public.is_super_admin()));

-- Écriture : service uniquement (Edge Functions) ou triggers internes.
create or replace function public.log_security_event(
  p_event_type text,
  p_severity   text default 'warning',
  p_user_id    uuid default null,
  p_ip         text default null,
  p_source     text default null,
  p_details    jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.security_events
    (event_type, severity, user_id, ip_address, source, details)
  values (
    left(coalesce(nullif(btrim(p_event_type), ''), 'unknown'), 80),
    case when p_severity in ('info', 'warning', 'critical')
         then p_severity else 'warning' end,
    p_user_id,
    left(p_ip, 64),
    left(p_source, 80),
    coalesce(p_details, '{}'::jsonb)
  );
end;
$$;

revoke execute on function public.log_security_event(text, text, uuid, text, text, jsonb)
  from public, anon, authenticated;
grant execute on function public.log_security_event(text, text, uuid, text, text, jsonb)
  to service_role;

-- Trace automatique d'un changement sensible : dans admin_audit_log si
-- l'auteur est un compte admin, sinon dans security_events (un joueur ou
-- un appel sans utilisateur qui touche ces colonnes est anormal ou système).
create or replace function public._audit_sensitive_change(
  p_action      text,
  p_target_type text,
  p_target_id   uuid,
  p_before      jsonb,
  p_after       jsonb
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is not null and exists (
    select 1 from public.profiles
    where id = v_uid and role in ('admin', 'super_admin')
  ) then
    insert into public.admin_audit_log
      (admin_id, action, target_type, target_id, before_state, after_state)
    values (v_uid, 'auto.' || p_action, p_target_type, p_target_id, p_before, p_after);
  else
    insert into public.security_events
      (event_type, severity, user_id, source, details)
    values (
      'change.' || p_action,
      'info',
      v_uid,
      'db_trigger',
      jsonb_build_object('target_type', p_target_type, 'target_id', p_target_id,
                         'before', p_before, 'after', p_after)
    );
  end if;
end;
$$;

revoke execute on function public._audit_sensitive_change(text, text, uuid, jsonb, jsonb)
  from public, anon, authenticated;

create or replace function public.trg_audit_profiles_privileges()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  k text;
  v_before jsonb := '{}'::jsonb;
  v_after  jsonb := '{}'::jsonb;
  o jsonb := to_jsonb(old);
  n jsonb := to_jsonb(new);
begin
  foreach k in array array['role', 'admin_allowed_countries', 'admin_allowed_sections',
                           'is_active', 'permanent_ban', 'deleted_at']
  loop
    if (o -> k) is distinct from (n -> k) then
      v_before := v_before || jsonb_build_object(k, o -> k);
      v_after  := v_after  || jsonb_build_object(k, n -> k);
    end if;
  end loop;
  if v_after <> '{}'::jsonb then
    perform public._audit_sensitive_change('profile_privileges', 'profile', new.id, v_before, v_after);
  end if;
  return null;
end;
$$;

drop trigger if exists trg_audit_profiles_privileges on public.profiles;
create trigger trg_audit_profiles_privileges
  after update of role, admin_allowed_countries, admin_allowed_sections,
                  is_active, permanent_ban, deleted_at
  on public.profiles
  for each row execute function public.trg_audit_profiles_privileges();

create or replace function public.trg_audit_status_change()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform public._audit_sensitive_change(
    tg_table_name || '_status', tg_table_name, new.id,
    jsonb_build_object('status', old.status),
    jsonb_build_object('status', new.status));
  return null;
end;
$$;

drop trigger if exists trg_audit_payments_status on public.payments;
create trigger trg_audit_payments_status
  after update of status on public.payments
  for each row when (old.status is distinct from new.status)
  execute function public.trg_audit_status_change();

drop trigger if exists trg_audit_payouts_status on public.payouts;
create trigger trg_audit_payouts_status
  after update of status on public.payouts
  for each row when (old.status is distinct from new.status)
  execute function public.trg_audit_status_change();

-- Matchs : seules les modifications faites PAR UN ADMIN sont tracées (les
-- joueurs et le serveur changent le statut en permanence).
create or replace function public.trg_audit_match_admin_edit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is not null and exists (
    select 1 from public.profiles
    where id = v_uid and role in ('admin', 'super_admin')
  ) then
    insert into public.admin_audit_log
      (admin_id, action, target_type, target_id, before_state, after_state)
    values (
      v_uid, 'auto.match_result', 'match', new.id,
      jsonb_build_object('status', old.status, 'score1', old.score1,
                         'score2', old.score2, 'winner_id', old.winner_id),
      jsonb_build_object('status', new.status, 'score1', new.score1,
                         'score2', new.score2, 'winner_id', new.winner_id));
  end if;
  return null;
end;
$$;

drop trigger if exists trg_audit_match_admin_edit on public.matches;
create trigger trg_audit_match_admin_edit
  after update of status, score1, score2, winner_id on public.matches
  for each row when (
    old.status is distinct from new.status
    or old.score1 is distinct from new.score1
    or old.score2 is distinct from new.score2
    or old.winner_id is distinct from new.winner_id)
  execute function public.trg_audit_match_admin_edit();

-- Journal d'audit : ajout seulement, date imposée par le serveur.
revoke all on public.admin_audit_log from anon;
revoke update, delete, truncate, references, trigger on public.admin_audit_log from authenticated;

create or replace function public.admin_audit_log_stamp()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.created_at := now();
  return new;
end;
$$;

drop trigger if exists trg_admin_audit_log_stamp on public.admin_audit_log;
create trigger trg_admin_audit_log_stamp
  before insert on public.admin_audit_log
  for each row execute function public.admin_audit_log_stamp();

-- ─── 4. Limitation de débit des Edge Functions ───────────────────────
create table if not exists public.edge_rate_limits (
  bucket       text primary key check (char_length(bucket) <= 200),
  window_start timestamptz not null,
  hits         integer not null
);

alter table public.edge_rate_limits enable row level security;
revoke all on public.edge_rate_limits from anon, authenticated;

-- true = requête autorisée ; false = plafond atteint dans la fenêtre.
create or replace function public.edge_rate_hit(
  p_bucket text,
  p_max integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_hits integer;
  v_cutoff timestamptz := now() - make_interval(secs => p_window_seconds);
begin
  insert into public.edge_rate_limits as r (bucket, window_start, hits)
  values (left(p_bucket, 200), now(), 1)
  on conflict (bucket) do update set
    hits = case when r.window_start < v_cutoff then 1 else r.hits + 1 end,
    window_start = case when r.window_start < v_cutoff then now() else r.window_start end
  returning hits into v_hits;
  return v_hits <= p_max;
end;
$$;

revoke execute on function public.edge_rate_hit(text, integer, integer)
  from public, anon, authenticated;
grant execute on function public.edge_rate_hit(text, integer, integer) to service_role;

-- Purge quotidienne (journal gardé 180 jours, compteurs 1 jour).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'purge-security-events';
    perform cron.schedule(
      'purge-security-events',
      '40 3 * * *',
      $job$
        delete from public.security_events where created_at < now() - interval '180 days';
        delete from public.edge_rate_limits where window_start < now() - interval '1 day';
      $job$
    );
  end if;
end;
$$;

-- ─── 5. Petites fermetures ───────────────────────────────────────────
-- Fonctions qui n'ont rien à faire sans connexion.
revoke execute on function public.count_user_referrals(uuid) from public, anon;
revoke execute on function public.count_user_referrals(uuid, text) from public, anon;
revoke execute on function public.competition_checkout_payment_options(uuid) from public, anon;
grant execute on function public.count_user_referrals(uuid) to authenticated, service_role;
grant execute on function public.count_user_referrals(uuid, text) to authenticated, service_role;
grant execute on function public.competition_checkout_payment_options(uuid) to authenticated, service_role;

-- Périmètre admin : lisible pour soi-même, par un admin, ou par le service.
create or replace function public.admin_allowed_countries(p_uid uuid)
returns text[]
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null
     and p_uid is distinct from auth.uid()
     and not public.is_admin() then
    raise exception 'Accès refusé' using errcode = '42501';
  end if;
  return (select admin_allowed_countries from public.profiles where id = p_uid);
end;
$$;

create or replace function public.admin_allowed_sections(p_uid uuid)
returns text[]
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null
     and p_uid is distinct from auth.uid()
     and not public.is_admin() then
    raise exception 'Accès refusé' using errcode = '42501';
  end if;
  return (select admin_allowed_sections from public.profiles where id = p_uid);
end;
$$;

alter function public.guard_signup_fraud() set search_path = public, pg_temp;

-- Preuve de paiement : remplaçable seulement tant que le paiement n'est
-- pas traité (avant : remplaçable à vie, y compris après validation).
drop policy if exists payment_proofs_owner_update on storage.objects;
create policy payment_proofs_owner_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'payment-proofs'
    and (auth.uid())::text = (storage.foldername(name))[2]
    and exists (
      select 1 from public.payments p
      where p.id::text = (storage.foldername(objects.name))[1]
        and p.user_id = auth.uid()
        and p.status in ('pending', 'processing', 'awaiting_admin')
    )
  );
