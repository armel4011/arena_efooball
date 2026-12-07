-- ════════════════════════════════════════════════════════════════════
-- pgTAP — durcissement sécurité (migration 20261207090000)
-- ════════════════════════════════════════════════════════════════════
-- Vérifie que :
--   - un joueur ne peut pas réécrire parrainage, appareil, e-mail,
--     ni la date de naissance une fois posée ; 18+ contrôlé serveur ;
--   - l'e-mail du profil créé par le client = e-mail du JWT ;
--   - totp_session_id n'est pas modifiable par le client ;
--   - 2FA imposée : is_admin() exige la session validée par TOTP ;
--   - security_events / edge_rate_hit hors de portée du client ;
--   - un changement de rôle est tracé ; le journal n'est pas modifiable.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(17);

insert into auth.users(id) values
  ('5ec00000-0000-0000-0000-0000000000a1'),  -- joueur
  ('5ec00000-0000-0000-0000-0000000000a2'),  -- admin
  ('5ec00000-0000-0000-0000-0000000000a3'),  -- super-admin
  ('5ec00000-0000-0000-0000-0000000000a4');  -- nouvel inscrit
insert into profiles(id,username,email,country_code,referral_code,role,is_active,permanent_ban,device_id) values
  ('5ec00000-0000-0000-0000-0000000000a1','sec_p1','secp1@ci.invalid','CM','SEC1','player',true,false,'dev-p1'),
  ('5ec00000-0000-0000-0000-0000000000a2','sec_ad','secad@ci.invalid','CM','SEC2','admin',true,false,'dev-ad'),
  ('5ec00000-0000-0000-0000-0000000000a3','sec_sa','secsa@ci.invalid','CM','SEC3','super_admin',true,false,'dev-sa');

create temp table _r(test text primary key, result text) on commit drop;
grant all on _r to authenticated, anon;

-- ─── Joueur ─────────────────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select throws_ok(
  $$update profiles set referred_by = 'SEC3' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  '42501', null, 'joueur : parrain non modifiable après inscription');
select throws_ok(
  $$update profiles set device_id = 'autre' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  '42501', null, 'joueur : identifiant d''appareil non modifiable');
select throws_ok(
  $$update profiles set email = 'x@ci.invalid' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  '42501', null, 'joueur : e-mail du profil non modifiable');
select throws_ok(
  $$update profiles set birth_date = current_date - interval '10 years' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  '42501', null, 'joueur : date de naissance de mineur refusée');
select lives_ok(
  $$update profiles set birth_date = date '1990-01-01' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  'joueur : date de naissance majeure acceptée si vide');
select lives_ok(
  $$update profiles set birth_date = date '1980-01-01', username = 'sec_p1a' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  'joueur : autre date de naissance ne bloque pas la mise à jour');
select is(
  (select birth_date from profiles where id = '5ec00000-0000-0000-0000-0000000000a1'),
  date '1990-01-01',
  'joueur : date de naissance déjà posée conservée');
select lives_ok(
  $$update profiles set username = 'sec_p1b' where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  'joueur : champs ordinaires toujours modifiables');
select throws_ok(
  $$update profiles set totp_session_id = gen_random_uuid() where id = '5ec00000-0000-0000-0000-0000000000a1'$$,
  null, null, 'joueur : session 2FA non inscriptible');

insert into _r select 'sec_events_rows', count(*)::text from public.security_events;

-- ─── Nouvel inscrit : e-mail imposé par le JWT ──────────────────────
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a4","role":"authenticated","email":"vrai@ci.invalid"}';
insert into public.profiles(id,username,email,country_code,role,is_active)
  values ('5ec00000-0000-0000-0000-0000000000a4','sec_new','faux@ci.invalid','CM','player',true);

-- ─── Admin, 2FA non imposée puis imposée ────────────────────────────
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a2","role":"authenticated","session_id":"11111111-1111-1111-1111-111111111111"}';
insert into _r select 'admin_flag_off', public.is_admin()::text;

reset role;
update app_config set value = 'true'::jsonb where key = 'admin_2fa_enforced';
set local role authenticated;
insert into _r select 'admin_flag_on_no_session', public.is_admin()::text;

reset role;
update profiles set totp_session_id = '11111111-1111-1111-1111-111111111111'
  where id = '5ec00000-0000-0000-0000-0000000000a2';
set local role authenticated;
insert into _r select 'admin_flag_on_session_ok', public.is_admin()::text;

set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a2","role":"authenticated","session_id":"22222222-2222-2222-2222-222222222222"}';
insert into _r select 'admin_flag_on_other_session', public.is_admin()::text;

reset role;
update app_config set value = 'false'::jsonb where key = 'admin_2fa_enforced';

-- ─── Super-admin : changement de rôle tracé, journal figé ───────────
-- (mise à jour faite en superuser pour isoler le trigger d'audit des
-- autres gardes ; auth.uid() vient des claims simulés)
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a3","role":"authenticated"}';
update profiles set role = 'admin' where id = '5ec00000-0000-0000-0000-0000000000a1';
set local role authenticated;
select throws_ok(
  $$delete from admin_audit_log$$,
  '42501', null, 'journal d''audit : suppression interdite');

reset role;

select ok(
  not has_function_privilege('authenticated', 'public.edge_rate_hit(text,integer,integer)', 'execute')
  and not has_function_privilege('anon', 'public.edge_rate_hit(text,integer,integer)', 'execute'),
  'edge_rate_hit réservé au service');
select ok(
  not has_function_privilege('authenticated', 'public.log_security_event(text,text,uuid,text,text,jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.log_security_event(text,text,uuid,text,text,jsonb)', 'execute'),
  'log_security_event réservé au service');
select is((select result from _r where test = 'sec_events_rows'), '0',
  'security_events illisible par un joueur');
select is((select email from profiles where id = '5ec00000-0000-0000-0000-0000000000a4'),
  'vrai@ci.invalid', 'inscription : e-mail du profil = e-mail du compte');
select is(
  (select string_agg(result, ',' order by test) from _r where test like 'admin_flag%'),
  'true,false,false,true',
  '2FA : off=admin ; on sans session / autre session = refus ; bonne session = admin');
select ok(
  exists (select 1 from admin_audit_log
          where action = 'auto.profile_privileges'
            and target_id = '5ec00000-0000-0000-0000-0000000000a1'
            and admin_id = '5ec00000-0000-0000-0000-0000000000a3'),
  'changement de rôle tracé dans admin_audit_log');
select is(
  (select array[public.edge_rate_hit('t:1', 2, 60), public.edge_rate_hit('t:1', 2, 60),
                public.edge_rate_hit('t:1', 2, 60)]),
  array[true, true, false],
  'edge_rate_hit : 3e requête au-delà du plafond refusée');

select * from finish();
rollback;
