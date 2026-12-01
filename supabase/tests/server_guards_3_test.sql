-- pgTAP — gardes serveur 3 (20261201170000) : chaque refus a son flux légitime.
begin;
alter table public.notifications disable trigger trg_notifications_dispatch;
select plan(45);
create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c3000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;
create function pg_temp.act(p_role text, p_uid uuid, p_sql text) returns text language plpgsql as $$
declare v_me text := current_user; v_r text := 'ok'; v_n int;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', p_role)::text, true);
  execute format('set local role %I', p_role);
  begin
    execute p_sql; get diagnostics v_n = row_count;
    if v_n = 0 then v_r := '0'; end if;
  exception when others then v_r := sqlstate;
  end;
  execute format('set local role %I', v_me);
  perform set_config('request.jwt.claims', '', true);
  return v_r;
end; $$;
create function pg_temp.p(i int, q text) returns text language sql as $$ select pg_temp.act('authenticated', pg_temp.u(i), q) $$;
insert into auth.users(id) select pg_temp.u(i) from unnest(array[1,2,3,4,5,6,7,8,9,91,92]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'sg3_' || i, 'sg3_' || i || '@ci.invalid', 'GA', 'SG3X' || i,
         (case i when 91 then 'super_admin' when 92 then 'admin' else 'player' end)::public.user_role
    from unnest(array[1,2,3,4,5,6,7,8,9,91,92]) i;
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  select pg_temp.u(c), 'SG3 ' || c, g, 'single_elimination', s::public.competition_status, now() + interval '1 hour', m, f, 'XAF', 'GA', false, pz, case when pz > 0 then '[10000]'::jsonb else '[]'::jsonb end
    from (values (501,'efootball','registration_closed',16,0,0),(502,'efootball','registration_closed',4,0,0),(503,'efootball','registration_closed',4,0,0),
                 (504,'efootball','registration_open',2,1000,0),(505,'efootball','cancelled',4,1000,0),(506,'efootball','registration_closed',4,0,10000),
                 (507,'draughts','registration_closed',2,0,0),(508,'efootball','registration_closed',4,0,0),(509,'efootball','registration_open',4,1000,0)) v(c,g,s,m,f,pz);
insert into public.competition_registrations(competition_id, player_id, status)
  select pg_temp.u(501), pg_temp.u(i), 'confirmed' from generate_series(1, 9) i
  union all select pg_temp.u(c), pg_temp.u(i), 'confirmed' from unnest(array[502,503,506,508]) c, generate_series(1, 4) i
  union all select pg_temp.u(507), pg_temp.u(i), 'confirmed' from generate_series(1, 2) i;
select public.generate_single_elim_bracket(pg_temp.u(c)) from unnest(array[501,502,503,506,507,508]) c;
select is((select count(*)::int from public.matches where competition_id = pg_temp.u(501) and round = 1 and player1_id is null and player2_id is null), 0, '9 joueurs : aucun match du 1er tour sans joueur');
do $$ begin for i in 1..6 loop update public.matches set status = 'completed', winner_id = player1_id, score1 = 1, score2 = 0, finished_at = now() where competition_id = pg_temp.u(501) and status = 'scheduled'; end loop; end $$;
select is((select status::text from public.competitions where id = pg_temp.u(501)), 'completed', '9 joueurs : le tournoi va au bout');
select is((select count(*)::int from public.competition_registrations where competition_id = pg_temp.u(501) and final_rank = 1), 1, '9 joueurs : un champion');
update public.matches set status = 'cancelled', finished_at = now() where competition_id = pg_temp.u(502) and round = 1;
select is((select status::text from public.matches where competition_id = pg_temp.u(502) and round = 2), 'cancelled', 'demies annulees : finale annulee');
select is((select status::text from public.competitions where id = pg_temp.u(502)), 'ongoing', 'sans champion, la competition reste ouverte');
update public.matches set status = 'completed', winner_id = player1_id, score1 = 1, score2 = 0, finished_at = now() where competition_id = pg_temp.u(503) and round = 1 and match_number = 1;
update public.matches set status = 'cancelled', finished_at = now() where competition_id = pg_temp.u(503) and round = 1 and match_number = 2;
select ok((select status = 'completed' and winner_id is not null from public.matches where competition_id = pg_temp.u(503) and round = 2), 'demie annulee en dernier : le finaliste present gagne');
select is((select status::text from public.competitions where id = pg_temp.u(503)), 'completed', 'et la competition se termine');
insert into public.payments(id, user_id, competition_id, amount_local, currency, provider, status, idempotency_key, country_code)
  select pg_temp.u(600 + i), pg_temp.u(i), pg_temp.u(504), 1000, 'XAF', 'mobile_money_manual', 'awaiting_admin', 'sg3-' || i, 'GA' from generate_series(1, 3) i;
insert into public.payments(id, user_id, competition_id, amount_local, currency, provider, status, idempotency_key, country_code)
  values (pg_temp.u(605), pg_temp.u(5), pg_temp.u(505), 1000, 'XAF', 'mobile_money_manual', 'awaiting_admin', 'sg3-5', 'GA'), (pg_temp.u(606), pg_temp.u(6), pg_temp.u(509), 1000, 'XAF', 'mobile_money_manual', 'awaiting_admin', 'sg3-6', 'GA');
update public.payments set status = 'succeeded' where id in (pg_temp.u(601), pg_temp.u(602));
select is((select count(*)::int from public.competition_registrations where competition_id = pg_temp.u(504) and status = 'confirmed'), 2, 'paiements valides dans la limite : inscrits');
update public.payments set status = 'succeeded' where id = pg_temp.u(603);
select is((select status from public.payments where id = pg_temp.u(603)), 'refund_pending', 'paiement en trop : a rembourser');
select is((select count(*)::int from public.competition_registrations where competition_id = pg_temp.u(504)), 2, 'paiement en trop : pas d''inscription');
update public.payments set status = 'succeeded' where id = pg_temp.u(605);
select is((select status from public.payments where id = pg_temp.u(605)), 'refund_pending', 'competition annulee : paiement valide a rembourser');
select is(pg_temp.p(4, format($q$insert into public.payments(user_id, competition_id, amount_local, currency, provider, status, idempotency_key, country_code) values (%L, %L, 1, 'USD', 'mobile_money_manual', 'awaiting_admin', 'sg3-7', 'GA')$q$, pg_temp.u(4), pg_temp.u(504))), 'ok', 'competition pleine : le paiement deja envoye laisse une trace');
select is((select amount_local || currency from public.payments where idempotency_key = 'sg3-7'), '1000.00XAF', 'montant et devise imposes');
select is(pg_temp.p(91, format('select public.cancel_competition(%L)', pg_temp.u(509))), 'ok', 'annulation par le super-admin');
select is((select status from public.payments where id = pg_temp.u(606)), 'awaiting_admin', 'annulation : paiement a verifier conserve');
select isnt(pg_temp.p(91, format('select public.delete_competition_cascade(%L)', pg_temp.u(509))), 'ok', 'suppression bloquee tant qu''un paiement est a verifier');
select is(pg_temp.p(92, format('update public.profiles set totp_enabled = not totp_enabled where id = %L', pg_temp.u(92))), '42501', 'un admin ne touche pas a sa double authentification');
select is(pg_temp.p(91, format('update public.profiles set last_totp_step = 1 where id = %L', pg_temp.u(91))), '42501', 'un super-admin non plus');
select is(pg_temp.p(1, format($q$update public.profiles set username = 'sg3_new' where id = %L$q$, pg_temp.u(1))), 'ok', 'un joueur modifie son profil');
select is(pg_temp.act('anon', null, 'delete from public.matches where false'), '42501', 'anon : aucune ecriture');
select is(pg_temp.act('anon', null, 'delete from public.public_profiles where false'), '42501', 'anon : vue en lecture seule');
select is(pg_temp.p(92, $q$update public.app_config set value = '1' where key = 'match_no_show_forfeit_minutes'$q$), '0', 'reglages : admin simple sans effet');
select is(pg_temp.p(92, format($q$insert into public.match_events(match_id, type, created_by, payload) select id, 'score_submitted', player1_id, '{}' from public.matches where competition_id = %L limit 1$q$, pg_temp.u(506))), '42501', 'pas d''evenement signe d''un autre');
select is(pg_temp.p(92, format($q$update public.matches set player1_ready = true where competition_id = %L and round = 1$q$, pg_temp.u(506))), '42501', 'cagnotte : presence fermee a l''admin simple');
select is(pg_temp.p(92, format($q$update public.matches set scheduled_at = now() - interval '1 day' where competition_id = %L and round = 1$q$, pg_temp.u(506))), '42501', 'cagnotte : pas de date passee');
select is(pg_temp.p(92, format($q$update public.matches set scheduled_at = now() + interval '1 day' where competition_id = %L and round = 1$q$, pg_temp.u(506))), 'ok', 'cagnotte : reprogrammation future permise');
select is(pg_temp.p(92, format($q$update public.competition_registrations set final_rank = 1 where competition_id = %L and player_id = %L$q$, pg_temp.u(506), pg_temp.u(1))), '42501', 'cagnotte : rang ferme a l''admin simple');
select is(pg_temp.p(92, format($q$update public.competitions set status = 'completed' where id = %L$q$, pg_temp.u(506))), '42501', 'cagnotte : cloture fermee a l''admin simple');
select is(pg_temp.p(92, format($q$update public.competitions set registration_currency = 'USD' where id = %L$q$, pg_temp.u(506))), '42501', 'devise fermee a l''admin simple');
update public.matches set status = 'completed', winner_id = player1_id, score1 = 1, score2 = 0, finished_at = now() where competition_id = pg_temp.u(506) and round = 1 and match_number = 1;
select is(pg_temp.p(92, format($q$update public.bracket_nodes set is_third_place_match = true where competition_id = %L$q$, pg_temp.u(506))), '42501', 'cagnotte : tableau fige des le premier match');
select is((select pg_temp.act('authenticated', coalesce(player1_id, player2_id), format('select public.forfeit_match(%L)', id)) from public.matches where competition_id = pg_temp.u(506) and round = 2), '22023', 'pas de forfait sans adversaire');
select is((select pg_temp.act('authenticated', player1_id, format('select public.flag_score_dispute(%L)', id)) from public.matches where competition_id = pg_temp.u(507)), '22023', 'dames : pas de litige de score');
select is((select pg_temp.act('authenticated', player1_id, format('select public.flag_score_dispute(%L)', id)) from public.matches where competition_id = pg_temp.u(508) and match_number = 1), '22023', 'pas de litige avant l''heure');
update public.matches set status = 'in_progress' where competition_id = pg_temp.u(507);
insert into public.draughts_games(match_id, white_id, black_id, board_fen, white_clock_ms, black_clock_ms, last_move_at)
  select id, player1_id, player2_id, 'x', 1000, 1000, now() - interval '1 hour' from public.matches where competition_id = pg_temp.u(507);
update public.matches set status = 'disputed' where competition_id = pg_temp.u(507);
select public.finalize_expired_draughts_timeouts();
select is((select status::text from public.matches where competition_id = pg_temp.u(507)), 'disputed', 'dames en litige : pas de defaite au temps');
update public.matches set status = 'in_progress' where competition_id = pg_temp.u(507);
select public.finalize_expired_draughts_timeouts();
select ok((select status = 'completed' and winner_id = player2_id from public.matches where competition_id = pg_temp.u(507)), 'dames en cours : le temps tranche toujours');
do $$ declare r record; begin for r in select id from public.matches where competition_id = pg_temp.u(508) and round = 1 loop update public.matches set status = 'completed', winner_id = player1_id, score1 = 2, score2 = 1, finished_at = now() where id = r.id; end loop; end $$;
insert into public.disputes(id, match_id, opened_by, status, reason) select pg_temp.u(700 + match_number), id, player2_id, 'admin_review', 'x' from public.matches where competition_id = pg_temp.u(508) and round = 1;
select is((select pg_temp.p(91, format('select public.resolve_dispute(%L, %L, %L, false, %L)', id, pg_temp.u(702), 'j', player2_id)) from public.matches where competition_id = pg_temp.u(508) and round = 1 and match_number = 1), '22023', 'litige d''un autre match refuse');
select is((select pg_temp.p(91, format('select public.resolve_dispute(%L, %L, %L, false, %L)', id, pg_temp.u(701), 'j', player2_id)) from public.matches where competition_id = pg_temp.u(508) and round = 1 and match_number = 1), 'ok', 'verdict inverse');
select ok((select f.player1_id = m.player2_id and f.status = 'scheduled' and f.scheduled_at is not null from public.matches m, public.matches f where m.competition_id = pg_temp.u(508) and m.round = 1 and m.match_number = 1 and f.competition_id = m.competition_id and f.round = 2), 'le nouveau vainqueur est en finale, finale programmee');
update public.matches set player1_ready = true, player2_ready = true, player1_team_name = 'A', player2_team_name = 'B' where competition_id = pg_temp.u(508) and round = 1 and match_number = 2;
select is((select pg_temp.p(91, format('select public.replay_match(%L, %L, %L, now() + interval ''1 hour'')', id, pg_temp.u(702), 'j')) from public.matches where competition_id = pg_temp.u(508) and round = 1 and match_number = 2), 'ok', 'match rejoue');
select ok((select not player1_ready and not player2_ready and player1_team_name is null and status = 'scheduled' from public.matches where competition_id = pg_temp.u(508) and round = 1 and match_number = 2), 'rejeu : presences et equipes remises a zero');
select ok((select player2_id is null and status = 'pending' and scheduled_at is null from public.matches where competition_id = pg_temp.u(508) and round = 2), 'rejeu : finale reouverte');
update public.matches set scheduled_at = now() - interval '3 hours' where competition_id = pg_temp.u(508) and round = 1 and match_number = 2;
select public.auto_forfeit_stale_matches();
select is((select status::text from public.matches where competition_id = pg_temp.u(508) and round = 1 and match_number = 2), 'cancelled', 'rejeu : les presences d''avant ne comptent plus');
alter table public.payouts disable trigger user;
insert into public.payouts(id, user_id, competition_id, amount_local, currency, status, rank, payout_provider, country_code) values
  (pg_temp.u(801), pg_temp.u(1), pg_temp.u(503), 100, 'XAF', 'validated', 1, 'mobile_money_manual', 'GA'), (pg_temp.u(802), pg_temp.u(2), pg_temp.u(503), 100, 'XAF', 'cancelled', 2, 'mobile_money_manual', 'GA');
update public.payouts set payee_phone = '1' where id = pg_temp.u(802);
select is(pg_temp.p(1, format($q$select public.claim_payout(%L, '077', 'Airtel')$q$, pg_temp.u(801))), 'ok', 'gain valide : reclamable');
select is(pg_temp.p(91, format('select public.mark_payout_paid(%L)', pg_temp.u(802))), '42501', 'gain annule : jamais paye');
select is((select count(*)::int from public.matches where competition_id = pg_temp.u(506) and status = 'completed'), 1, 'cagnotte : seul le match joue est termine');
select * from finish();
rollback;
