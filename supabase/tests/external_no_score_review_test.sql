-- pgTAP — match externe joué sans score → examen admin
-- (20261210150000_external_no_score_review).
begin;
select plan(8);

alter table public.notifications disable trigger trg_notifications_dispatch;
update public.app_config set value = '90'::jsonb where key = 'no_score_review_minutes';

create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c9400000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;

insert into auth.users(id) select pg_temp.u(i) from unnest(array[1,2]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'ns_' || i, 'ns_' || i || '@ci.invalid', 'GA', 'NSX' || i, 'player'::public.user_role
    from unnest(array[1,2]) i;

insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(501), 'NS_EF', 'efootball', 'single_elimination', 'ongoing', now() - interval '3 hours', 2, 0, 'XAF', 'GA', false, 0, '[]'),
         (pg_temp.u(502), 'NS_CH', 'chess',     'single_elimination', 'ongoing', now() - interval '3 hours', 2, 0, 'XAF', 'GA', false, 0, '[]');

-- 701 : joué, aucun score, 2 h après l'heure       → examen admin
-- 702 : joué, aucun score, 1 h après l'heure       → intact (trop tôt)
-- 703 : un score déclaré, 2 h après l'heure        → hors périmètre (autre tâche)
-- 704 : échecs, 2 h après l'heure                  → hors périmètre
insert into public.matches(id, competition_id, round, player1_id, player2_id, home_player_id, status, scheduled_at, room_code) values
  (pg_temp.u(701), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), pg_temp.u(1), 'in_progress', now() - interval '2 hours', 'ABC'),
  (pg_temp.u(702), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), pg_temp.u(1), 'in_progress', now() - interval '1 hour', 'ABC'),
  (pg_temp.u(703), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), pg_temp.u(1), 'in_progress', now() - interval '2 hours', 'ABC'),
  (pg_temp.u(704), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), pg_temp.u(1), 'in_progress', now() - interval '2 hours', null);
insert into public.match_events(match_id, type, created_by, payload, created_at)
  values (pg_temp.u(703), 'score_submitted', pg_temp.u(1), '{"score1":1,"score2":0}', now() - interval '1 hour');

select is(public.escalate_external_matches_without_score(), 1, 'un seul match concerné');
select is((select status::text from public.matches where id = pg_temp.u(701)), 'disputed', 'match joué sans score : en litige');
select is((select status || '/' || reason from public.disputes where match_id = pg_temp.u(701)),
          'admin_review/no_score_declared', 'examen admin');
select is((select status::text from public.matches where id = pg_temp.u(702)), 'in_progress', 'trop tôt : intact');
select is((select status::text from public.matches where id = pg_temp.u(703)), 'in_progress', 'score déclaré : autre traitement');
select is((select status::text from public.matches where id = pg_temp.u(704)), 'in_progress', 'échecs : hors périmètre');
select is(public.escalate_external_matches_without_score(), 0, 'second passage : rien à refaire');
select ok(not has_function_privilege('authenticated', 'public.escalate_external_matches_without_score()', 'execute'),
          'réservé au serveur');

select * from finish();
rollback;
