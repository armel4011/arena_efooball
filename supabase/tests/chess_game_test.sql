-- pgTAP — jeu d'échecs in-app (20261202150000) : catalogue, gardes, coups
-- atomiques, mort subite, horloge, accès.
begin;
select plan(22);
alter table public.notifications disable trigger trg_notifications_dispatch;
create function pg_temp.t(p_l text, a text, b text) returns text language sql as $$ select is(a, b, p_l) $$;
create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c5000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.p(i int, q text) returns text language plpgsql as $$
declare v_r text := 'ok';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(i), 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin execute q; exception when others then v_r := sqlstate; end;
  set local role postgres; perform set_config('request.jwt.claims', '', true);
  return v_r;
end; $$;

insert into auth.users(id) select pg_temp.u(i) from unnest(array[1,2,3]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'ch_' || i, 'ch_' || i || '@ci.invalid', 'GA', 'CHX' || i, 'player'::public.user_role
    from unnest(array[1,2,3]) i;

-- ─── Catalogue ───────────────────────────────────────────────────────
select pg_temp.t('jeu actif', (select is_enabled::text from public.game_settings where game = 'chess'), 'true');
select pg_temp.t('regles', (select (rules_text like 'RÈGLES DE LA PARTIE — Échecs%')::text from public.game_rules where game = 'chess'), 'true');
select pg_temp.t('interet', pg_temp.p(1, $q$select public.set_game_interests(array['chess'])$q$), 'ok');
select pg_temp.t('interet pose', (select game_interests::text from public.profiles where id = pg_temp.u(1)), '{chess}');

insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(501), 'CH', 'chess', 'single_elimination', 'ongoing', now(), 2, 0, 'XAF', 'GA', false, 0, '[]'),
         (pg_temp.u(502), 'CHF', 'efootball', 'single_elimination', 'ongoing', now(), 2, 0, 'XAF', 'GA', false, 0, '[]');
select pg_temp.t('competition creee', (select game from public.competitions where id = pg_temp.u(501)), 'chess');

insert into public.matches(id, competition_id, round, player1_id, player2_id, status, scheduled_at) values
  (pg_temp.u(601), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now()),
  (pg_temp.u(602), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now()),
  (pg_temp.u(603), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'scheduled', now() - interval '2 hours'),
  (pg_temp.u(604), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now());

-- ─── Gardes ──────────────────────────────────────────────────────────
do $$ begin
  insert into public.chess_games(match_id, white_id, black_id, fen) values (pg_temp.u(602), pg_temp.u(1), pg_temp.u(2), 'x');
  perform set_config('ch.autre_jeu', 'allowed', true);
exception when others then perform set_config('ch.autre_jeu', sqlstate, true);
end $$;
select pg_temp.t('partie hors echecs', current_setting('ch.autre_jeu'), '42501');
select pg_temp.t('ecriture joueur', pg_temp.p(1, $q$insert into public.chess_games(match_id, white_id, black_id, fen) values ('c5000000-0000-0000-0000-000000000601', 'c5000000-0000-0000-0000-000000000001', 'c5000000-0000-0000-0000-000000000002', 'x')$q$), '42501');
select pg_temp.t('rpc joueur', (has_function_privilege('authenticated', 'public.chess_commit(jsonb)', 'execute')
  or has_function_privilege('authenticated', 'public.chess_finish(uuid,text,text,uuid)', 'execute')
  or has_function_privilege('anon', 'public.chess_commit(jsonb)', 'execute'))::text, 'false');
select pg_temp.t('litige refuse', pg_temp.p(1, $q$select public.flag_score_dispute('c5000000-0000-0000-0000-000000000601')$q$), '22023');

-- ─── Coups atomiques + mort subite ───────────────────────────────────
insert into public.chess_games(id, match_id, white_id, black_id, fen, white_clock_ms, black_clock_ms)
  values (pg_temp.u(701), pg_temp.u(601), pg_temp.u(1), pg_temp.u(2), 'start', 600000, 600000);
create function pg_temp.mv(g uuid, ply int, res text, reason text default null) returns text language sql as $$
  select (public.chess_commit(jsonb_build_object('game_id', g, 'ply', ply, 'player_id', pg_temp.u(1),
    'uci', 'e2e4', 'san', 'e4', 'fen', 'f' || ply, 'turn', case ply % 2 when 1 then 'black' else 'white' end,
    'positions', '{}'::jsonb, 'last_move', '{"from":"e2","to":"e4"}'::jsonb,
    'white_ms', 590000, 'black_ms', 600000, 'result', res, 'reason', reason))) ->> 'ok' $$;
select pg_temp.t('coup 1', pg_temp.mv(pg_temp.u(701), 1, 'ongoing'), 'true');
select pg_temp.t('coup rejoue', pg_temp.mv(pg_temp.u(701), 1, 'ongoing'), 'false');
select pg_temp.t('etat', (select fen || ply || current_turn || white_clock_ms || (last_move ->> 'to') from public.chess_games where id = pg_temp.u(701)), 'f11black590000e4');
select pg_temp.t('historique', (select string_agg(uci || '/' || san, ',') from public.chess_moves where game_id = pg_temp.u(701)), 'e2e4/e4');
select pg_temp.t('nulle KO', pg_temp.mv(pg_temp.u(701), 2, 'draw', 'stalemate'), 'true');
select pg_temp.t('partie 2 inversee', (select game_number || (white_id = pg_temp.u(2))::text || status || white_clock_ms from public.chess_games where match_id = pg_temp.u(601) and game_number = 2), '2trueactive600000');
select pg_temp.t('match ouvert', (select status::text from public.matches where id = pg_temp.u(601)), 'in_progress');
select pg_temp.t('decisif', (select pg_temp.mv(id, 1, 'black', 'checkmate') from public.chess_games where match_id = pg_temp.u(601) and game_number = 2), 'true');
-- Partie 2 : blancs = joueur 2, donc noirs = joueur 1 gagne.
select pg_temp.t('resultat', (select status || (winner_id = pg_temp.u(1))::text || score1 || score2 from public.matches where id = pg_temp.u(601)), 'completedtrue10');
select pg_temp.t('evenement', (select payload ->> 'reason' from public.match_events where match_id = pg_temp.u(601) and type = 'score_validated'), 'checkmate');
select pg_temp.t('refinir', (select public.chess_finish(id, 'white', 'resign', pg_temp.u(2)) ->> 'ok' from public.chess_games where match_id = pg_temp.u(601) and game_number = 2), 'false');

-- ─── Horloge : temps des noirs écoulé → les blancs gagnent ───────────
insert into public.chess_games(id, match_id, white_id, black_id, fen, current_turn, white_clock_ms, black_clock_ms, last_move_at)
  values (pg_temp.u(702), pg_temp.u(604), pg_temp.u(1), pg_temp.u(2), '4k3/8/8/8/8/8/8/R3K3 b - - 0 40', 'black', 5000, 1000, now() - interval '1 minute');
select public.finalize_expired_chess_timeouts();
select pg_temp.t('chute drapeau', (select status || end_reason from public.chess_games where id = pg_temp.u(702)), 'white_wontimeout');

-- ─── Pas de forfait automatique pour un match d'échecs ───────────────
select public.auto_forfeit_stale_matches();
select pg_temp.t('pas de forfait auto', (select status::text from public.matches where id = pg_temp.u(603)), 'scheduled');

select * from finish();
rollback;
