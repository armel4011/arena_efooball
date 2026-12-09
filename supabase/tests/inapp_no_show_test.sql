-- pgTAP — dames / échecs : forfait automatique quand la partie n'a jamais
-- démarré (20261209120000_inapp_no_show). Incident « DOUCEUR » 2026-12-08.
begin;
select plan(15);
alter table public.notifications disable trigger trg_notifications_dispatch;
create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c9000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;

insert into auth.users(id) select pg_temp.u(i) from unnest(array[1,2]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'ns_' || i, 'ns_' || i || '@ci.invalid', 'GA', 'NSX' || i, 'player'::public.user_role
    from unnest(array[1,2]) i;

insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(501), 'NS_D', 'draughts', 'single_elimination', 'ongoing', now() - interval '2 hours', 2, 0, 'XAF', 'GA', false, 0, '[]'),
         (pg_temp.u(502), 'NS_C', 'chess', 'single_elimination', 'ongoing', now() - interval '2 hours', 2, 0, 'XAF', 'GA', false, 0, '[]'),
         (pg_temp.u(503), 'NS_F', 'efootball', 'single_elimination', 'ongoing', now() - interval '2 hours', 2, 0, 'XAF', 'GA', false, 0, '[]');

-- 601 : seul le joueur 1 est venu                 → forfait, il gagne
-- 602 : personne n'est venu                       → annulé
-- 603 : les deux sont venus, pas de partie (échecs) → litige admin
-- 604 : la partie a été créée                     → intact (horloge)
-- 605 : délai pas encore écoulé                   → intact
-- 606 : football                                  → hors périmètre
-- 607 : match en cours sans partie, rejoué depuis : seul le joueur 2
--       revenu après le rejeu                     → forfait, il gagne
insert into public.matches(id, competition_id, round, player1_id, player2_id, status, scheduled_at, replayed_at) values
  (pg_temp.u(601), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'scheduled',   now() - interval '1 hour', null),
  (pg_temp.u(602), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour', null),
  (pg_temp.u(603), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour', null),
  (pg_temp.u(604), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour', null),
  (pg_temp.u(605), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '5 minutes', null),
  (pg_temp.u(606), pg_temp.u(503), 1, pg_temp.u(1), pg_temp.u(2), 'scheduled',   now() - interval '1 hour', null),
  (pg_temp.u(607), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour', now() - interval '50 minutes');

insert into public.match_events(match_id, type, created_by, created_at) values
  (pg_temp.u(601), 'room_joined', pg_temp.u(1), now() - interval '58 minutes'),
  (pg_temp.u(603), 'room_joined', pg_temp.u(1), now() - interval '58 minutes'),
  (pg_temp.u(603), 'room_joined', pg_temp.u(2), now() - interval '57 minutes'),
  (pg_temp.u(604), 'room_joined', pg_temp.u(1), now() - interval '58 minutes'),
  -- 607 : le joueur 1 n'était là qu'AVANT le rejeu, le joueur 2 après.
  (pg_temp.u(607), 'room_joined', pg_temp.u(1), now() - interval '58 minutes'),
  (pg_temp.u(607), 'room_joined', pg_temp.u(2), now() - interval '45 minutes');

insert into public.draughts_games(match_id, game_number, white_id, black_id, board_fen)
  values (pg_temp.u(604), 1, pg_temp.u(1), pg_temp.u(2), 'x');

select is(public.auto_forfeit_inapp_no_show(), 4, '4 matchs traités');

select is((select status::text from public.matches where id = pg_temp.u(601)), 'forfeited', 'un seul présent : forfait');
select is((select winner_id from public.matches where id = pg_temp.u(601)), pg_temp.u(1), 'le présent gagne');
select is((select payload ->> 'reason' from public.match_events where match_id = pg_temp.u(601) and type = 'forfeit'),
          'auto_timeout_no_show', 'trace du forfait');

select is((select status::text from public.matches where id = pg_temp.u(602)), 'cancelled', 'personne : annulé');
select is((select winner_id from public.matches where id = pg_temp.u(602)), null::uuid, 'pas de vainqueur');

select is((select status::text from public.matches where id = pg_temp.u(603)), 'disputed', 'les deux présents : litige');
select is((select reason || '/' || status from public.disputes where match_id = pg_temp.u(603)),
          'inapp_game_not_started/admin_review', 'litige pour l''admin');

select is((select status::text from public.matches where id = pg_temp.u(604)), 'in_progress', 'partie créée : intact');
select is((select status::text from public.matches where id = pg_temp.u(605)), 'in_progress', 'délai non écoulé : intact');
select is((select status::text from public.matches where id = pg_temp.u(606)), 'scheduled', 'football : hors périmètre');

select is((select status::text from public.matches where id = pg_temp.u(607)), 'forfeited', 'rejeu : seule la présence après le rejeu compte');
select is((select winner_id from public.matches where id = pg_temp.u(607)), pg_temp.u(2), 'le joueur revenu après le rejeu gagne');

select is(public.auto_forfeit_inapp_no_show(), 0, 'second passage : rien à refaire');
select ok(not has_function_privilege('authenticated', 'public.auto_forfeit_inapp_no_show()', 'execute'),
          'réservé au serveur');

select * from finish();
rollback;
