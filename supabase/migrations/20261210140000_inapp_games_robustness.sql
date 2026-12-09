-- ════════════════════════════════════════════════════════════════════
-- Dames / échecs et tableau final (audit compétitions du 2026-12-09)
-- ════════════════════════════════════════════════════════════════════
--   1. Heure serveur (`server_now`) : l'app corrige le décalage de
--      l'horloge du téléphone pour décompter le temps des parties.
--   2. Mort subite : uniquement en élimination directe (un championnat sans
--      poule rejouait les nulles à l'infini) et plafonnée
--      (`inapp_sudden_death_max_games`, 5 parties) ; au-delà, le match part
--      en examen admin, qui désigne le qualifié.
--   3. Match pour la 3e place : créé côté serveur quand la compétition
--      l'active (seul le générateur de l'app le faisait).
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Heure serveur ───────────────────────────────────────────────
create or replace function public.server_now()
returns timestamptz
language sql
stable
set search_path to 'pg_temp'
as $$ select now() $$;

revoke all on function public.server_now() from public;
grant execute on function public.server_now() to anon, authenticated;

-- ─── 2. Mort subite ─────────────────────────────────────────────────
insert into public.app_config (key, value)
values ('inapp_sudden_death_max_games', '5'::jsonb)
on conflict (key) do nothing;

-- Issue d'une partie nulle : 'replay' (mort subite), 'draw' (le nul
-- compte : poule / championnat) ou 'admin' (plafond atteint).
create or replace function public._inapp_draw_outcome(
  p_match_id uuid, p_group_id uuid, p_phase_id uuid, p_game_number integer
) returns text
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_max    integer;
  v_format text;
begin
  -- Le nul compte en poule et en championnat (un championnat généré sans
  -- poule n'a pas de group_id : c'est lui qui rejouait les nulles à l'infini).
  select c.format::text into v_format
    from public.matches m
    join public.competitions c on c.id = m.competition_id
   where m.id = p_match_id;
  if p_group_id is not null or v_format = 'round_robin' then
    return 'draw';
  end if;
  select (value #>> '{}')::integer into v_max
    from public.app_config where key = 'inapp_sudden_death_max_games';
  if p_game_number >= greatest(coalesce(v_max, 5), 1) then
    return 'admin';
  end if;
  return 'replay';
end;
$$;

revoke all on function public._inapp_draw_outcome(uuid, uuid, uuid, integer)
  from public, anon, authenticated;

-- Plafond atteint : litige en examen admin (verdict = choix du qualifié).
create or replace function public._inapp_draw_to_admin(
  p_match_id uuid, p_opened_by uuid, p_game text, p_games integer
) returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  update public.matches set status = 'disputed', updated_at = now()
   where id = p_match_id;
  if not exists (select 1 from public.disputes
                  where match_id = p_match_id
                    and status in ('open', 'bot_review', 'admin_review')) then
    insert into public.disputes
      (match_id, opened_by, status, reason, escalation_level, evidence)
    values (p_match_id, p_opened_by, 'admin_review', 'sudden_death_limit', 3,
            jsonb_build_object('auto', true, 'game', p_game, 'games_played', p_games));
  end if;
end;
$$;

revoke all on function public._inapp_draw_to_admin(uuid, uuid, text, integer)
  from public, anon, authenticated;

create or replace function public.draughts_commit(p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_match  public.matches;
  v_game   public.draughts_games;
  v_new    public.draughts_games;
  v_result text := p ->> 'result';
  v_policy text;
begin
  select m.* into v_match from public.matches m
    join public.draughts_games g on g.match_id = m.id
   where g.id = (p ->> 'game_id')::uuid for update of m;
  select * into v_game from public.draughts_games
   where id = (p ->> 'game_id')::uuid for update;
  -- Coup concurrent, rejoué, ou partie close entre-temps : rien n'est écrit.
  if v_game.id is null or v_game.status <> 'active'
     or v_match.status::text <> 'in_progress'
     or v_game.ply + 1 <> (p ->> 'ply')::int then
    return jsonb_build_object('ok', false);
  end if;

  insert into public.draughts_moves
    (game_id, ply, player_id, move_json, board_after_fen, parent_fen_hash)
  values (v_game.id, v_game.ply + 1, (p ->> 'player_id')::uuid, p -> 'move',
          p ->> 'fen', p ->> 'parent_hash');
  update public.draughts_games
     set board_fen = p ->> 'fen', current_turn = p ->> 'turn', ply = v_game.ply + 1,
         sterile_plies = (p ->> 'sterile')::int, endgame_plies = (p ->> 'endgame')::int,
         position_counts = p -> 'positions',
         white_clock_ms = (p ->> 'white_ms')::bigint,
         black_clock_ms = (p ->> 'black_ms')::bigint,
         last_move_at = now(), updated_at = now()
   where id = v_game.id;

  if v_result = 'sudden_death' then
    v_policy := public._inapp_draw_outcome(v_match.id, v_match.group_id,
                                           v_match.phase_id, v_game.game_number);
    if v_policy = 'draw' then
      v_result := 'draw';
    elsif v_policy = 'admin' then
      update public.draughts_games set status = 'draw', updated_at = now()
       where id = v_game.id;
      perform public._inapp_draw_to_admin(v_match.id, (p ->> 'player_id')::uuid,
                                          'draughts', v_game.game_number);
      return jsonb_build_object('ok', true, 'admin_review', true);
    end if;
  end if;

  if v_result in ('white', 'black', 'draw') then
    perform public.draughts_finish(v_game.id, v_result, (p ->> 'player_id')::uuid);
  elsif v_result = 'sudden_death' then
    update public.draughts_games set status = 'draw' where id = v_game.id;
    insert into public.draughts_games
      (match_id, game_number, white_id, black_id, current_turn, board_fen, ply,
       sterile_plies, endgame_plies, position_counts, status,
       white_clock_ms, black_clock_ms, last_move_at)
    values (v_game.match_id, v_game.game_number + 1, v_game.black_id, v_game.white_id,
            'white', p ->> 'initial_fen', 0, 0, 0,
            jsonb_build_object(p ->> 'initial_fen', 1), 'active',
            (p ->> 'clock_ms')::bigint, (p ->> 'clock_ms')::bigint, now())
    returning * into v_new;
    return jsonb_build_object('ok', true, 'game', to_jsonb(v_new));
  elsif v_result <> 'ongoing' then
    raise exception 'Issue inconnue' using errcode = '22023';
  end if;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.chess_finish(
  p_game_id uuid, p_winner text, p_reason text, p_by uuid
) returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_match  public.matches;
  v_game   public.chess_games;
  v_new    public.chess_games;
  v_winner uuid;
  v_policy text;
begin
  if p_winner not in ('white', 'black', 'draw') then
    raise exception 'Issue inconnue' using errcode = '22023';
  end if;
  -- Toujours le match puis la partie : pas d'interblocage avec la tâche planifiée.
  select m.* into v_match from public.matches m
    join public.chess_games g on g.match_id = m.id
   where g.id = p_game_id for update of m;
  select * into v_game from public.chess_games where id = p_game_id for update;
  if v_game.id is null or v_game.status <> 'active'
     or v_match.status::text <> 'in_progress' then
    return jsonb_build_object('ok', false);
  end if;

  update public.chess_games
     set status = case p_winner when 'draw' then 'draw' else p_winner || '_won' end,
         end_reason = p_reason, updated_at = now()
   where id = p_game_id;

  if p_winner = 'draw' then
    v_policy := public._inapp_draw_outcome(v_match.id, v_match.group_id,
                                           v_match.phase_id, v_game.game_number);
    -- Nulle en élimination directe : on rejoue, couleurs inversées.
    if v_policy = 'replay' then
      insert into public.chess_games
        (match_id, game_number, white_id, black_id, current_turn, fen, ply,
         position_counts, status, clock_initial_ms, white_clock_ms, black_clock_ms,
         last_move_at)
      values (v_game.match_id, v_game.game_number + 1, v_game.black_id, v_game.white_id,
              'white', 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1', 0,
              jsonb_build_object('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -', 1),
              'active', v_game.clock_initial_ms, v_game.clock_initial_ms,
              v_game.clock_initial_ms, now())
      returning * into v_new;
      return jsonb_build_object('ok', true, 'game', to_jsonb(v_new));
    elsif v_policy = 'admin' then
      perform public._inapp_draw_to_admin(v_match.id, p_by, 'chess', v_game.game_number);
      return jsonb_build_object('ok', true, 'admin_review', true);
    end if;
  end if;

  v_winner := case p_winner when 'white' then v_game.white_id
                            when 'black' then v_game.black_id end;
  update public.matches
     set status = 'completed', winner_id = v_winner, finished_at = now(),
         score1 = case when v_winner = player1_id then 1 else 0 end,
         score2 = case when v_winner = player2_id then 1 else 0 end
   where id = v_match.id;
  insert into public.match_events (match_id, type, created_by, payload)
  select id, 'score_validated', p_by,
         jsonb_build_object('via', 'chess', 'reason', p_reason, 'winner_id', winner_id,
                            'score1', score1, 'score2', score2)
    from public.matches where id = v_match.id;
  return jsonb_build_object('ok', true);
end;
$$;

-- ─── 3. Match pour la 3e place ───────────────────────────────────────
-- Ajouté au tableau d'élimination directe quand la compétition passe « en
-- cours » : les perdants des demi-finales y sont envoyés
-- (`cascade_match_winner` suit `loser_next_node_id`).
create or replace function public._add_third_place_match(p_competition_id uuid)
returns boolean
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_total    integer;
  v_phase    uuid;
  v_semis    uuid[];
  v_match_id uuid;
  v_node_id  uuid;
begin
  if exists (select 1 from public.bracket_nodes
              where competition_id = p_competition_id and is_third_place_match) then
    return false;
  end if;

  select max(round_number) into v_total
    from public.bracket_nodes
   where competition_id = p_competition_id and not is_third_place_match;
  if coalesce(v_total, 0) < 2 then
    return false;
  end if;

  select array_agg(id order by position_in_round), min(phase_id::text)::uuid
    into v_semis, v_phase
    from public.bracket_nodes
   where competition_id = p_competition_id
     and not is_third_place_match
     and round_number = v_total - 1;
  if coalesce(array_length(v_semis, 1), 0) <> 2 then
    return false;
  end if;

  insert into public.matches (competition_id, phase_id, round, match_number, status)
  values (p_competition_id, v_phase, v_total,
          (select coalesce(max(match_number), 0) + 1 from public.matches
            where competition_id = p_competition_id),
          'pending'::match_status)
  returning id into v_match_id;

  insert into public.bracket_nodes
    (competition_id, phase_id, round_number, position_in_round, total_rounds,
     match_id, is_grand_final, is_third_place_match)
  values (p_competition_id, v_phase, v_total, 1, v_total, v_match_id, false, true)
  returning id into v_node_id;

  update public.bracket_nodes set loser_next_node_id = v_node_id, loser_next_position = 'player1'
   where id = v_semis[1];
  update public.bracket_nodes set loser_next_node_id = v_node_id, loser_next_position = 'player2'
   where id = v_semis[2];
  return true;
end;
$$;

revoke all on function public._add_third_place_match(uuid) from public, anon, authenticated;

create or replace function public._third_place_on_start()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  if new.status::text = 'ongoing' and old.status::text <> 'ongoing'
     and new.format::text = 'single_elimination'
     and coalesce(new.third_place_match, false) then
    begin
      perform public._add_third_place_match(new.id);
    exception when others then
      raise warning '_add_third_place_match % : %', new.id, sqlerrm;
    end;
  end if;
  return null;
end;
$$;

revoke all on function public._third_place_on_start() from public, anon, authenticated;

drop trigger if exists z_third_place_on_start on public.competitions;
create trigger z_third_place_on_start
  after update of status on public.competitions
  for each row execute function public._third_place_on_start();
