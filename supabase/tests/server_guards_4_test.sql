-- pgTAP — gardes serveur 4 (20261202120000) : dames, comptes, notifications.
begin;
select plan(24);
alter table public.notifications disable trigger trg_notifications_dispatch;
create function pg_temp.t(p_l text, a text, b text) returns text language sql as $$ select is(a, b, p_l) $$;
select pg_temp.t('storage', (select string_agg(policyname,',' order by policyname) from pg_policies where schemaname='storage' and policyname like 'match_proofs_owner%'), 'match_proofs_owner_insert,match_proofs_owner_select,match_proofs_owner_update');
create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c4000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.p(i int, q text) returns text language plpgsql as $$
declare v_r text := 'ok';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(i), 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin execute q; exception when others then v_r := sqlstate; end;
  set local role postgres; perform set_config('request.jwt.claims', '', true);
  return v_r;
end; $$;
insert into auth.users(id, raw_user_meta_data) select pg_temp.u(i), '{"full_name":"X"}' from unnest(array[1,2,3,91,92]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role, device_id, whatsapp_number)
  select pg_temp.u(i), 'sg4_' || i, 'sg4_' || i || '@ci.invalid', 'GA', 'SG4X' || i, (case i when 91 then 'super_admin' when 92 then 'admin' else 'player' end)::public.user_role, 'dev' || i, null from unnest(array[1,2,3,91,92]) i;
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(501), 'SG4', 'draughts', 'single_elimination', 'ongoing', now(), 2, 0, 'XAF', 'GA', false, 0, '[]'), (pg_temp.u(502), 'SG4B', 'efootball', 'single_elimination', 'completed', now(), 2, 0, 'XAF', 'GA', false, 1000, '[1000]');
insert into public.matches(id, competition_id, round, player1_id, player2_id, status, scheduled_at) values (pg_temp.u(601), pg_temp.u(501), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now());
insert into public.draughts_games(id, match_id, white_id, black_id, board_fen, white_clock_ms, black_clock_ms) values (pg_temp.u(701), pg_temp.u(601), pg_temp.u(1), pg_temp.u(2), 'x', 1000, 1000);
create function pg_temp.mv(g uuid, ply int, res text) returns text language sql as $$ select (public.draughts_commit(jsonb_build_object('game_id', g, 'ply', ply, 'player_id', pg_temp.u(1), 'move', '{"from":1,"to":2}'::jsonb, 'fen', 'f' || ply, 'parent_hash', 'h', 'turn', case ply % 2 when 1 then 'black' else 'white' end, 'sterile', 0, 'endgame', 0, 'positions', '{}'::jsonb, 'white_ms', 900, 'black_ms', 800, 'result', res, 'initial_fen', 'INIT', 'clock_ms', 600000))) ->> 'ok' $$;
select pg_temp.t('coup 1', pg_temp.mv(pg_temp.u(701), 1, 'ongoing'), 'true');
select pg_temp.t('coup rejoue', pg_temp.mv(pg_temp.u(701), 1, 'ongoing'), 'false');
select pg_temp.t('etat', (select board_fen || ply || current_turn || white_clock_ms from public.draughts_games where id = pg_temp.u(701)), 'f11black900');
select pg_temp.t('mort subite', pg_temp.mv(pg_temp.u(701), 2, 'sudden_death'), 'true');
select pg_temp.t('partie 2 inversee', (select game_number || (white_id = pg_temp.u(2))::text || status from public.draughts_games where match_id = pg_temp.u(601) and game_number = 2), '2trueactive');
select pg_temp.t('ancienne close', pg_temp.mv(pg_temp.u(701), 3, 'ongoing'), 'false');
select pg_temp.t('decisif', (select pg_temp.mv(id, 1, 'black') from public.draughts_games where match_id = pg_temp.u(601) and game_number = 2), 'true');
select pg_temp.t('resultat', (select status || (winner_id = pg_temp.u(1))::text || score1 || score2 from public.matches where id = pg_temp.u(601)), 'completedtrue10');
select pg_temp.t('evenement', (select count(*)::text from public.match_events where match_id = pg_temp.u(601) and type = 'score_validated'), '1');
select pg_temp.t('refinir', (select public.draughts_finish(id, 'white', pg_temp.u(2))::text from public.draughts_games where match_id = pg_temp.u(601) and game_number = 2), 'false');
insert into public.payments(user_id, competition_id, amount_local, currency, provider, status, idempotency_key, country_code, payer_phone) values (pg_temp.u(2), pg_temp.u(502), 10, 'XAF', 'mobile_money_manual', 'awaiting_admin', 'sg4', 'GA', '077');
select pg_temp.t('suppression argent', pg_temp.p(2, 'select public.request_account_deletion(null)'), 'AR002');
select pg_temp.t('suppression admin', pg_temp.p(92, 'select public.request_account_deletion(null)'), '42501');
select pg_temp.t('suppression joueur', pg_temp.p(3, $q$select public.request_account_deletion('je pars')$q$), 'ok');
select pg_temp.t('suppression posee', (select (deleted_at is not null and not is_active)::text from public.profiles where id = pg_temp.u(3)), 'true');
select pg_temp.t('deux fois', pg_temp.p(3, 'select public.request_account_deletion(null)'), '42501');
insert into auth.identities(id, user_id, provider, provider_id, identity_data) values (gen_random_uuid(), pg_temp.u(3), 'google', 'g-sg4', '{"sub":"1"}');
insert into public.stream_comments(match_id, author_id, content) values (pg_temp.u(601), pg_temp.u(3), 'x');
select public.anonymize_deleted_account(pg_temp.u(3));
select pg_temp.t('anonyme', (select (device_id is null and email like '%deleted.invalid' and anonymized_at is not null and username like 'del_%')::text from public.profiles where id = pg_temp.u(3)), 'true');
select pg_temp.t('identite', (select count(*)::text from auth.identities where user_id = pg_temp.u(3)) || (select raw_user_meta_data::text from auth.users where id = pg_temp.u(3)), '0{}');
select pg_temp.t('commentaires', (select count(*)::text from public.stream_comments where author_id = pg_temp.u(3)), '0');
update public.profiles set fcm_token = 'tok' where id = pg_temp.u(1);
delete from public.notifications where user_id = pg_temp.u(1);
insert into public.notifications(user_id, type, title, created_at) values (pg_temp.u(1), 'match_result', 'a', now() - interval '5 minutes'), (pg_temp.u(1), 'call_invite', 'b', now() - interval '5 minutes'), (pg_temp.u(1), 'match_result', 'c', now());
select public._retry_unsent_notifications();
select pg_temp.t('relance', (select string_agg(title || push_attempts, ',' order by title) from public.notifications where user_id = pg_temp.u(1)), 'a1,b0,c0');
insert into public.anti_cheat_events(profile_id, type, severity, data) values (pg_temp.u(1), 'chat_abuse', 2, '{}');
select pg_temp.t('clone admin', pg_temp.p(92, format('select public.regenerate_competition(%L)', pg_temp.u(502))), '42501');
select pg_temp.t('clone super', pg_temp.p(91, format('select public.regenerate_competition(%L)', pg_temp.u(502))), 'ok');
select pg_temp.t('clone pays', (select country_code from public.competitions where name like 'SG4B (%'), 'GA');
select pg_temp.t('fichiers', (select count(*)::text from public.personal_storage_objects(pg_temp.u(1))), '0');
select * from finish();
rollback;
