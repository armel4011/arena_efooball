-- pgTAP — jeux externes : validation serveur du score et délai de grâce preuve
-- (20261210120000_external_score_server_finalize). Audit compétitions 2026-12-09.
begin;
select plan(19);

alter table public.matches disable trigger trg_matches_cascade_winner;
alter table public.matches disable trigger trg_matches_finalize_competition;
alter table public.matches disable trigger trg_matches_increment_stats;
alter table public.matches disable trigger trg_matches_recalc_group_standings;
alter table public.matches disable trigger z_auto_schedule_next_round_on_match_complete;
alter table public.matches disable trigger trg_notify_match_room_activated_upd;
alter table public.notifications disable trigger trg_notifications_dispatch;

update public.app_config set value = '10'::jsonb where key = 'proof_commit_grace_minutes';
update public.app_config set value = '20'::jsonb where key = 'score_missing_minutes';
update public.app_config set value = 'false'::jsonb where key = 'proof_gate_enforced';

create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c9100000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;

insert into auth.users(id) select pg_temp.u(i) from unnest(array[1,2]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'es_' || i, 'es_' || i || '@ci.invalid', 'GA', 'ESX' || i, 'player'::public.user_role
    from unnest(array[1,2]) i;

insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(501), 'ES_PRIZE', 'efootball', 'single_elimination', 'ongoing', now() - interval '2 hours', 2, 1000, 'XAF', 'GA', false, 50000, '[]'),
         (pg_temp.u(502), 'ES_FREE',  'efootball', 'single_elimination', 'ongoing', now() - interval '2 hours', 2, 0,    'XAF', 'GA', false, 0,     '[]'),
         (pg_temp.u(503), 'ES_CHESS', 'chess',     'single_elimination', 'ongoing', now() - interval '2 hours', 2, 0,    'XAF', 'GA', false, 0,     '[]');

-- 701 : prix, scores concordants à l'instant, pas de preuve  → attend (app et cron)
-- 702 : prix, concordants il y a 15 min, pas de preuve         → validé + trace proof_missing
-- 703 : sans prix, concordants, personne dans la salle          → validé par le serveur
-- 704 : scores divergents depuis 5 min                          → litige « désaccord »
-- 705 : un seul score depuis 30 min, délai du match écoulé      → litige admin score_missing
-- 706 : un seul score depuis 5 min                              → intact
-- 707 : prix, concordants à l'instant, preuve scellée           → validé par l'app
-- 708 : échecs                                                  → hors périmètre
insert into public.matches(id, competition_id, round, player1_id, player2_id, status, scheduled_at) values
  (pg_temp.u(701), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(702), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(703), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(704), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(705), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(706), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(707), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
  (pg_temp.u(708), pg_temp.u(503), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour');

insert into public.match_events(match_id, type, created_by, payload, created_at)
select m, 'score_submitted', p, jsonb_build_object('score1', s1, 'score2', s2), now() - ago
from (values
  (701, 1, 3, 1, interval '0'),          (701, 2, 3, 1, interval '0'),
  (702, 1, 3, 1, interval '16 minutes'), (702, 2, 3, 1, interval '15 minutes'),
  (703, 1, 2, 0, interval '3 minutes'),  (703, 2, 2, 0, interval '3 minutes'),
  (704, 1, 2, 0, interval '6 minutes'),  (704, 2, 0, 2, interval '5 minutes'),
  (705, 1, 1, 0, interval '30 minutes'),
  (706, 2, 0, 1, interval '5 minutes'),
  (707, 1, 3, 1, interval '0'),          (707, 2, 3, 1, interval '0'),
  (708, 1, 1, 0, interval '30 minutes'), (708, 2, 1, 0, interval '30 minutes')
) as v(mi, pi, s1, s2, ago)
cross join lateral (select pg_temp.u(v.mi) as m, pg_temp.u(v.pi) as p) x;

insert into public.streams(match_id, player_id, provider, is_public, is_active, proof_sha256, proof_committed_at)
  values (pg_temp.u(707), pg_temp.u(1), 'native_recorder', false, false, repeat('a', 64), now());

-- L'app du joueur 2 appelle la finalisation sur 701 (sans preuve) et 707 (avec).
set local role authenticated;
set local request.jwt.claims = '{"sub":"c9100000-0000-0000-0000-000000000002"}';
select public.finalize_match_score(pg_temp.u(701));
select public.finalize_match_score(pg_temp.u(707));
reset role;

select is((select status::text from public.matches where id = pg_temp.u(701)), 'in_progress',
          'preuve attendue : pas de litige immédiat');
select is((select count(*)::int from public.match_events where match_id = pg_temp.u(701) and type = 'proof_missing'), 0,
          'preuve attendue : pas de trace proof_missing');
select is((select status::text from public.matches where id = pg_temp.u(707)), 'completed',
          'preuve scellée : validé par l''app');

select is(public.auto_finalize_external_scores(), 4, '4 matchs traités par le serveur');

select is((select status::text from public.matches where id = pg_temp.u(701)), 'in_progress',
          'délai de grâce : le serveur attend aussi');
select is((select status::text from public.matches where id = pg_temp.u(702)), 'completed',
          'délai écoulé, porte non imposée : validé');
select is((select count(*)::int from public.match_events where match_id = pg_temp.u(702) and type = 'proof_missing'), 1,
          'délai écoulé : trace proof_missing');
select is((select status::text || '/' || winner_id::text from public.matches where id = pg_temp.u(703)),
          'completed/' || pg_temp.u(1)::text, 'sans salle ouverte : validé, le joueur 1 gagne');
select is((select payload ->> 'via' from public.match_events where match_id = pg_temp.u(703) and type = 'score_validated'),
          'server_auto', 'validation tracée comme serveur');
select is((select status::text from public.matches where id = pg_temp.u(704)), 'disputed', 'scores divergents : litige');
select is((select status || '/' || reason from public.disputes where match_id = pg_temp.u(704)),
          'open/Désaccord sur le score', 'litige de désaccord ouvert');
select is((select status::text from public.matches where id = pg_temp.u(705)), 'disputed', 'un seul score : litige');
select is((select status || '/' || reason from public.disputes where match_id = pg_temp.u(705)),
          'admin_review/score_missing', 'l''admin tranche le score manquant');
select is((select status::text from public.matches where id = pg_temp.u(706)), 'in_progress', 'score récent : on attend l''autre');
select is((select status::text from public.matches where id = pg_temp.u(708)), 'in_progress', 'échecs : hors périmètre');

-- La preuve du vainqueur de 701 arrive : validation sans attendre le cron.
insert into public.streams(match_id, player_id, provider, is_public, is_active)
  values (pg_temp.u(701), pg_temp.u(1), 'native_recorder', false, false);
update public.streams set proof_sha256 = repeat('b', 64), proof_committed_at = now()
 where match_id = pg_temp.u(701) and player_id = pg_temp.u(1);
select is((select status::text from public.matches where id = pg_temp.u(701)), 'completed',
          'preuve scellée : validé immédiatement');
select is((select count(*)::int from public.match_events where match_id = pg_temp.u(701) and type = 'proof_missing'), 0,
          'aucune trace proof_missing');

select is(public.auto_finalize_external_scores(), 0, 'second passage : rien à refaire');
select ok(not has_function_privilege('authenticated', 'public.auto_finalize_external_scores()', 'execute')
          and not has_function_privilege('authenticated', 'public._finalize_match_core(uuid, uuid, text)', 'execute'),
          'réservé au serveur');

select * from finish();
rollback;
