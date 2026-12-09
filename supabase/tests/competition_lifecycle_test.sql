-- pgTAP — cycle de vie des compétitions (20261210130000_competition_lifecycle).
-- Audit compétitions du 2026-12-09.
begin;
select plan(16);
alter table public.notifications disable trigger trg_notifications_dispatch;

create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c9200000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;

-- Joueurs 1..8 + super-admin 90.
insert into auth.users(id) select pg_temp.u(i) from generate_series(1, 8) i union all select pg_temp.u(90);
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'lc_' || i, 'lc_' || i || '@ci.invalid', 'GA', 'LCX' || i, 'player'::public.user_role
    from generate_series(1, 8) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  values (pg_temp.u(90), 'lc_admin', 'lc_admin@ci.invalid', 'GA', 'LCXADM', 'super_admin');

-- ═══ 1. Poules puis élimination : passage des qualifiés ═══════════════
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution, format_config)
  values (pg_temp.u(501), 'LC_GRP', 'efootball', 'groups_then_knockout', 'registration_closed', now() - interval '1 hour', 8, 0, 'XAF', 'GA', false, 0, '[]',
          '{"group_count": 2, "qualifiers_per_group": 2}');
insert into public.competition_registrations(competition_id, player_id, status)
  select pg_temp.u(501), pg_temp.u(i), 'confirmed' from generate_series(1, 8) i;

select public.generate_groups_then_knockout_bracket(pg_temp.u(501));

-- Toutes les rencontres de poule : le joueur 1 du match gagne 1-0.
update public.matches
   set status = 'completed', score1 = 1, score2 = 0, winner_id = player1_id, finished_at = now()
 where competition_id = pg_temp.u(501) and group_id is not null;

select is((select count(*)::int from public.matches m join public.phases p on p.id = m.phase_id
            where m.competition_id = pg_temp.u(501) and p.type = 'knockout' and m.round = 1
              and m.player1_id is not null and m.player2_id is not null), 2,
          'les 4 qualifiés sont placés au 1er tour du tableau');
select is((select count(*)::int from public.matches m join public.phases p on p.id = m.phase_id
            where m.competition_id = pg_temp.u(501) and p.type = 'knockout' and m.round = 1
              and m.status = 'scheduled' and m.scheduled_at is not null), 2,
          'le 1er tour du tableau est programmé');
select is((select count(*)::int from public.matches m
             join public.phases p on p.id = m.phase_id
             join public.group_memberships g1 on g1.profile_id = m.player1_id
             join public.group_memberships g2 on g2.profile_id = m.player2_id
            where m.competition_id = pg_temp.u(501) and p.type = 'knockout' and m.round = 1
              and g1.group_id <> g2.group_id), 2,
          'chaque match oppose deux poules différentes');
select is((select count(*)::int from public.matches m join public.phases p on p.id = m.phase_id
             join public.group_memberships g on g.profile_id = m.player1_id
            where m.competition_id = pg_temp.u(501) and p.type = 'knockout' and m.round = 1
              and g.position = 1), 2, 'les premiers de poule reçoivent');
select is((select status from public.phases where competition_id = pg_temp.u(501) and type = 'groups'),
          'completed', 'phase de poules terminée');
select is(public.advance_group_qualifiers(pg_temp.u(501)), 0, 'second passage : rien à refaire');

-- ═══ 2. Finale annulée : alerte admin ════════════════════════════════
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(502), 'LC_FINAL', 'efootball', 'single_elimination', 'ongoing', now() - interval '1 hour', 2, 0, 'XAF', 'GA', false, 0, '[]');
insert into public.matches(id, competition_id, round, player1_id, player2_id, status, scheduled_at)
  values (pg_temp.u(601), pg_temp.u(502), 1, pg_temp.u(1), pg_temp.u(2), 'in_progress', now() - interval '1 hour');
insert into public.phases(id, competition_id, phase_order, type, status)
  values (pg_temp.u(801), pg_temp.u(502), 1, 'knockout', 'in_progress');
insert into public.bracket_nodes(phase_id, competition_id, round_number, position_in_round, total_rounds, match_id, is_grand_final)
  values (pg_temp.u(801), pg_temp.u(502), 1, 0, 1, pg_temp.u(601), true);

update public.matches set status = 'cancelled', finished_at = now() where id = pg_temp.u(601);

select is((select status::text from public.competitions where id = pg_temp.u(502)), 'ongoing',
          'finale annulée : compétition non clôturée');
select ok((select last_bracket_error like 'Finale terminée sans vainqueur%' from public.competitions where id = pg_temp.u(502)),
          'motif visible côté admin');
select is((select count(*)::int from public.notifications where user_id = pg_temp.u(90) and type = 'competition_attention'), 1,
          'le super-admin est prévenu');

-- ═══ 3. « Démarrer maintenant » en championnat ════════════════════════
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(503), 'LC_RR', 'efootball', 'round_robin', 'registration_open', now() + interval '1 hour', 8, 0, 'XAF', 'GA', false, 0, '[]');
insert into public.competition_registrations(competition_id, player_id, status)
  select pg_temp.u(503), pg_temp.u(i), 'confirmed' from generate_series(1, 4) i;

-- ═══ 4. Tableau généré à la main : activation ═════════════════════════
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(504), 'LC_MANUAL', 'efootball', 'single_elimination', 'registration_closed', now() - interval '1 hour', 2, 0, 'XAF', 'GA', false, 0, '[]');
insert into public.matches(id, competition_id, round, player1_id, player2_id, status)
  values (pg_temp.u(602), pg_temp.u(504), 1, pg_temp.u(3), pg_temp.u(4), 'pending');

set local role authenticated;
set local request.jwt.claims = '{"sub":"c9200000-0000-0000-0000-000000000090"}';
select public.start_competition_now(pg_temp.u(503));
select public.activate_competition_bracket(pg_temp.u(504));
reset role;

select is((select status::text from public.competitions where id = pg_temp.u(503)), 'ongoing',
          'championnat démarré : en cours');
select ok((select count(*) from public.matches where competition_id = pg_temp.u(503) and status = 'scheduled') > 0,
          'championnat démarré : 1re journée programmée');
select is((select status::text || '/' || (scheduled_at is not null)::text from public.matches where id = pg_temp.u(602)),
          'scheduled/true', 'tableau manuel : 1er tour programmé');
select is((select status::text from public.competitions where id = pg_temp.u(504)), 'ongoing',
          'tableau manuel : compétition en cours');

-- ═══ 5. Reprogrammation d'un match d'échecs en cours ══════════════════
insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee, registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
  values (pg_temp.u(505), 'LC_CHESS', 'chess', 'single_elimination', 'ongoing', now() - interval '1 hour', 2, 0, 'XAF', 'GA', false, 0, '[]');
insert into public.matches(id, competition_id, round, player1_id, player2_id, status, scheduled_at)
  values (pg_temp.u(603), pg_temp.u(505), 1, pg_temp.u(5), pg_temp.u(6), 'in_progress', now() - interval '20 minutes');
insert into public.chess_games(match_id, game_number, white_id, black_id, fen)
  values (pg_temp.u(603), 1, pg_temp.u(5), pg_temp.u(6), 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');

update public.matches set status = 'scheduled', scheduled_at = now() + interval '1 hour' where id = pg_temp.u(603);

select is((select status from public.chess_games where match_id = pg_temp.u(603)), 'aborted',
          'reprogrammé : l''ancienne partie est abandonnée');

select ok(not has_function_privilege('authenticated', 'public.advance_group_qualifiers(uuid)', 'execute'),
          'passage des qualifiés : appel direct réservé au serveur');
select ok(has_function_privilege('authenticated', 'public.admin_advance_group_qualifiers(uuid)', 'execute'),
          'relance manuelle disponible (gardée admin)');

select * from finish();
rollback;
