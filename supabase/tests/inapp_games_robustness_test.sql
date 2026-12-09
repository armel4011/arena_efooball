-- pgTAP — dames/échecs et 3e place (20261210140000_inapp_games_robustness).
begin;
select plan(11);
alter table public.notifications disable trigger trg_notifications_dispatch;

create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c9300000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;

insert into auth.users(id) select pg_temp.u(i) from generate_series(1, 4) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'ig_' || i, 'ig_' || i || '@ci.invalid', 'GA', 'IGX' || i, 'player'::public.user_role
    from generate_series(1, 4) i;

-- 1. Heure serveur.
select ok(has_function_privilege('authenticated', 'public.server_now()', 'execute'),
          'server_now accessible à l''app');

-- 2. Mort subite aux échecs.
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(501), 'IG_KO', 'chess', 'single_elimination', 'ongoing', now() - interval '1 hour', 2, 0, 'XAF', 'GA', false, 0, '[]'),
         (pg_temp.u(502), 'IG_RR', 'chess', 'round_robin', 'ongoing', now() - interval '1 hour', 2, 0, 'XAF', 'GA', false, 0, '[]');
insert into public.phases(id, competition_id, phase_order, type, status)
  values (pg_temp.u(801), pg_temp.u(501), 1, 'knockout', 'in_progress');
insert into public.matches(id, competition_id, phase_id, round, player1_id, player2_id, status, scheduled_at)
  values (pg_temp.u(601), pg_temp.u(501), pg_temp.u(801), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour'),
         (pg_temp.u(602), pg_temp.u(501), pg_temp.u(801), 1, pg_temp.u(3), pg_temp.u(4), 'in_progress', now() - interval '1 hour'),
         (pg_temp.u(603), pg_temp.u(502), null, 1, pg_temp.u(1), pg_temp.u(3), 'in_progress', now() - interval '1 hour');
insert into public.chess_games(id, match_id, game_number, white_id, black_id, fen)
  values (pg_temp.u(701), pg_temp.u(601), 1, pg_temp.u(1), pg_temp.u(2), 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'),
         (pg_temp.u(702), pg_temp.u(602), 5, pg_temp.u(3), pg_temp.u(4), 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'),
         (pg_temp.u(703), pg_temp.u(603), 1, pg_temp.u(1), pg_temp.u(3), 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');

select ok(public.chess_finish(pg_temp.u(701), 'draw', 'stalemate', pg_temp.u(1)) ? 'game',
          'élimination directe, 1re nulle : nouvelle partie');
select is((select count(*)::int from public.chess_games where match_id = pg_temp.u(601) and status = 'active'), 1,
          'la partie suivante est active');

select ok(public.chess_finish(pg_temp.u(702), 'draw', 'stalemate', pg_temp.u(3)) ? 'admin_review',
          'plafond atteint : examen admin');
select is((select status::text from public.matches where id = pg_temp.u(602)), 'disputed',
          'match en litige');
select is((select status || '/' || reason from public.disputes where match_id = pg_temp.u(602)),
          'admin_review/sudden_death_limit', 'litige à trancher par l''admin');
select is((select count(*)::int from public.chess_games where match_id = pg_temp.u(602) and status = 'active'), 0,
          'aucune nouvelle partie');

select public.chess_finish(pg_temp.u(703), 'draw', 'stalemate', pg_temp.u(1));
select is((select status::text || '/' || coalesce(winner_id::text, 'nul') from public.matches where id = pg_temp.u(603)),
          'completed/nul', 'championnat : la nulle compte, pas de mort subite');

-- 3. Match pour la 3e place.
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution, third_place_match)
  values (pg_temp.u(503), 'IG_3P', 'efootball', 'single_elimination', 'registration_closed', now() + interval '1 hour', 4, 0, 'XAF', 'GA', false, 0, '[]', true);
insert into public.competition_registrations(competition_id, player_id, status)
  select pg_temp.u(503), pg_temp.u(i), 'confirmed' from generate_series(1, 4) i;

select public.generate_single_elim_bracket(pg_temp.u(503));

select is((select count(*)::int from public.bracket_nodes where competition_id = pg_temp.u(503) and is_third_place_match), 1,
          'match pour la 3e place créé');
select is((select count(*)::int from public.bracket_nodes bn
             join public.bracket_nodes t on t.id = bn.loser_next_node_id and t.is_third_place_match
            where bn.competition_id = pg_temp.u(503)), 2,
          'les deux demi-finales y envoient leur perdant');
select is(public._add_third_place_match(pg_temp.u(503)), false, 'pas de doublon');

select * from finish();
rollback;
