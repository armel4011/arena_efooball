-- ════════════════════════════════════════════════════════════════════
-- Jeu d'échecs (« chess ») — joué DANS l'app, comme les dames
-- ════════════════════════════════════════════════════════════════════
-- Cadence rapide 10+0 (10 min par joueur, sans incrément). L'AUTORITÉ
-- (validation de chaque coup, horloge, fin de partie) est l'Edge Function
-- `chess-game` (service_role), qui écrit via chess_commit / chess_finish.
--
-- Fin de partie :
--   * mat, abandon, temps → victoire (match 1-0) ;
--   * pat, matériel insuffisant, triple répétition, 50 coups, temps tombé
--     face à un roi seul → nulle ;
--   * nulle en poule (group_id) → match terminé sans vainqueur ;
--   * nulle en élimination directe → MORT SUBITE : nouvelle partie, couleurs
--     inversées, horloges neuves (même logique que les dames).
--
-- Rien d'autre ne change pour les jeux existants : contraintes élargies,
-- et les fonctions qui traitaient les dames à part traitent désormais
-- les deux jeux in-app de la même façon.
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Catalogue : contraintes élargies ────────────────────────────
alter table public.competitions drop constraint if exists competitions_game_check;
alter table public.competitions add constraint competitions_game_check
  check (game in ('efootball', 'draughts', 'ea_sports_fc', 'dream_league', 'chess'));

alter table public.game_rules drop constraint if exists game_rules_game_check;
alter table public.game_rules add constraint game_rules_game_check
  check (game in ('efootball', 'draughts', 'ea_sports_fc', 'dream_league', 'chess'));

alter table public.profiles drop constraint if exists profiles_game_interests_valid;
alter table public.profiles add constraint profiles_game_interests_valid
  check (game_interests is null or game_interests <@
    array['efootball', 'draughts', 'ea_sports_fc', 'dream_league', 'chess']::text[]);

alter table public.tutorial_video drop constraint if exists tutorial_video_game_chk;
alter table public.tutorial_video add constraint tutorial_video_game_chk
  check (game is null or game in
    ('efootball', 'draughts', 'ea_sports_fc', 'dream_league', 'chess'));

-- Sondage d'intérêt : la liste autorisée vit dans la fonction.
do $do$
declare
  v_def text := replace(pg_get_functiondef(
    'public.set_game_interests(text[])'::regprocedure), E'\r', '');
  v_new text;
begin
  v_new := replace(v_def, $a$'ea_sports_fc', 'dream_league'];$a$,
                          $b$'ea_sports_fc', 'dream_league', 'chess'];$b$);
  if v_new = v_def then raise exception 'set_game_interests : ancre liste'; end if;
  execute v_new;
end;
$do$;

-- Actif dès la mise en ligne.
insert into public.game_settings (game, is_enabled) values ('chess', true)
on conflict (game) do nothing;

insert into public.game_rules (game, rules_text) values
('chess', $rules$RÈGLES DE LA PARTIE — Échecs

1. La partie se joue DANS l'application Arena : aucune autre appli n'est nécessaire.
2. Cadence rapide : 10 minutes par joueur, sans incrément. Ton horloge tourne pendant ton tour.
3. Couleurs : le joueur à domicile a les Blancs et commence.
4. Chaque coup est vérifié par le serveur : un coup illégal est refusé.
5. Victoire : échec et mat, abandon de l'adversaire ou temps de l'adversaire écoulé.
6. Nulle : pat, matériel insuffisant, triple répétition de la position ou 50 coups sans prise ni mouvement de pion. Si ton temps tombe alors que l'adversaire n'a plus que son roi, la partie est nulle.
7. En élimination directe, une nulle est rejouée immédiatement (couleurs inversées) jusqu'à ce qu'il y ait un vainqueur. En poule, la nulle est acceptée.
8. La partie démarre quand les deux joueurs sont dans la salle. Quitter l'application ne met pas l'horloge en pause.$rules$)
on conflict (game) do nothing;

-- ─── 2. Tables ───────────────────────────────────────────────────────
create table public.chess_games (
  id               uuid primary key default gen_random_uuid(),
  match_id         uuid not null references public.matches(id) on delete cascade,
  game_number      int  not null default 1,
  white_id         uuid not null references public.profiles(id) on delete cascade,
  black_id         uuid not null references public.profiles(id) on delete cascade,
  current_turn     text not null default 'white'
                     check (current_turn in ('white', 'black')),
  fen              text not null,
  ply              int  not null default 0,
  status           text not null default 'active'
                     check (status in
                       ('active', 'white_won', 'black_won', 'draw', 'aborted')),
  end_reason       text check (end_reason in
                     ('checkmate', 'resign', 'timeout', 'stalemate', 'insufficient',
                      'threefold', 'fifty_moves', 'timeout_insufficient', 'aborted')),
  last_move        jsonb,                    -- {from,to,promotion?,san} : surbrillance
  position_counts  jsonb not null default '{}'::jsonb, -- triple répétition
  clock_initial_ms bigint not null default 600000,
  white_clock_ms   bigint,
  black_clock_ms   bigint,
  last_move_at     timestamptz not null default now(),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (match_id, game_number)
);

create index idx_chess_games_match on public.chess_games (match_id);
create index idx_chess_games_white on public.chess_games (white_id);
create index idx_chess_games_black on public.chess_games (black_id);
create unique index chess_games_one_active_per_match
  on public.chess_games (match_id) where (status = 'active');

comment on table public.chess_games is
  'Partie d''échecs in-app liée à un match (plusieurs en mort subite). '
  'Écriture réservée à l''Edge Function chess-game (service_role).';

create table public.chess_moves (
  id          uuid primary key default gen_random_uuid(),
  game_id     uuid not null references public.chess_games(id) on delete cascade,
  ply         int  not null,
  player_id   uuid not null references public.profiles(id) on delete cascade,
  uci         text not null,               -- e2e4, e7e8q
  san         text not null,               -- e4, exd8=Q+
  fen_after   text not null,
  created_at  timestamptz not null default now(),
  unique (game_id, ply)
);

create index idx_chess_moves_player on public.chess_moves (player_id);

comment on table public.chess_moves is
  'Coups d''une partie d''échecs (replay / arbitrage). Écriture service_role only.';

-- Lecture : tout utilisateur connecté (spectateurs, comme les dames).
-- Écriture : aucune policy → seul le service_role écrit.
alter table public.chess_games enable row level security;
alter table public.chess_moves enable row level security;

create policy chess_games_select on public.chess_games
  for select to authenticated using ((select auth.uid()) is not null);
create policy chess_moves_select on public.chess_moves
  for select to authenticated using ((select auth.uid()) is not null);

revoke insert, update, delete, truncate on public.chess_games, public.chess_moves
  from anon, authenticated;

alter publication supabase_realtime add table public.chess_games;
alter publication supabase_realtime add table public.chess_moves;

-- ─── 3. Gardes ───────────────────────────────────────────────────────
-- Une partie n'existe que pour un match d'échecs en cours.
create function public.guard_chess_game_insert()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not exists (
    select 1 from public.matches m
      join public.competitions c on c.id = m.competition_id
     where m.id = new.match_id and c.game = 'chess'
       and m.status::text = 'in_progress'
  ) then
    raise exception 'Partie d''echecs impossible pour ce match' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_chess_game_insert() from public, anon, authenticated;

create trigger trg_chess_games_guard_insert
  before insert on public.chess_games
  for each row execute function public.guard_chess_game_insert();

-- Fin de match par une autre voie (arbitrage, forfait) → plus de partie active.
create function public.close_chess_games_on_match_end()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.chess_games
     set status = 'aborted', end_reason = 'aborted', updated_at = now()
   where match_id = new.id and status = 'active';
  return new;
end;
$$;
revoke all on function public.close_chess_games_on_match_end() from public, anon, authenticated;

create trigger trg_matches_close_chess
  after update of status on public.matches
  for each row
  when (new.status in ('completed', 'forfeited', 'cancelled')
        and old.status is distinct from new.status)
  execute function public.close_chess_games_on_match_end();

-- ─── 4. Fin de partie (une seule transaction) ───────────────────────
-- p_winner : 'white' | 'black' | 'draw'. Retour : {ok, game?} — `game` est la
-- nouvelle partie de mort subite quand une nulle survient en élimination.
create function public.chess_finish(
  p_game_id uuid, p_winner text, p_reason text, p_by uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_match  public.matches;
  v_game   public.chess_games;
  v_new    public.chess_games;
  v_winner uuid;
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

  -- Nulle en élimination directe : on rejoue, couleurs inversées.
  if p_winner = 'draw' and v_match.group_id is null then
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

-- Un coup = une transaction : coup, état, horloges et éventuelle fin.
-- p : game_id, ply, player_id, uci, san, fen, turn, positions, last_move,
--     white_ms, black_ms, result ('ongoing'|'white'|'black'|'draw'), reason.
create function public.chess_commit(p jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_match  public.matches;
  v_game   public.chess_games;
  v_result text := p ->> 'result';
begin
  if v_result not in ('ongoing', 'white', 'black', 'draw') then
    raise exception 'Issue inconnue' using errcode = '22023';
  end if;
  select m.* into v_match from public.matches m
    join public.chess_games g on g.match_id = m.id
   where g.id = (p ->> 'game_id')::uuid for update of m;
  select * into v_game from public.chess_games
   where id = (p ->> 'game_id')::uuid for update;
  -- Coup concurrent, rejoué, ou partie close entre-temps : rien n'est écrit.
  if v_game.id is null or v_game.status <> 'active'
     or v_match.status::text <> 'in_progress'
     or v_game.ply + 1 <> (p ->> 'ply')::int then
    return jsonb_build_object('ok', false);
  end if;

  insert into public.chess_moves (game_id, ply, player_id, uci, san, fen_after)
  values (v_game.id, v_game.ply + 1, (p ->> 'player_id')::uuid,
          p ->> 'uci', p ->> 'san', p ->> 'fen');
  update public.chess_games
     set fen = p ->> 'fen', current_turn = p ->> 'turn', ply = v_game.ply + 1,
         position_counts = p -> 'positions', last_move = p -> 'last_move',
         white_clock_ms = (p ->> 'white_ms')::bigint,
         black_clock_ms = (p ->> 'black_ms')::bigint,
         last_move_at = now(), updated_at = now()
   where id = v_game.id;

  if v_result = 'ongoing' then
    return jsonb_build_object('ok', true);
  end if;
  return public.chess_finish(v_game.id, v_result, p ->> 'reason',
                             (p ->> 'player_id')::uuid);
end;
$$;

revoke all on function public.chess_finish(uuid, text, text, uuid) from public, anon, authenticated;
revoke all on function public.chess_commit(jsonb) from public, anon, authenticated;
grant execute on function public.chess_finish(uuid, text, text, uuid) to service_role;
grant execute on function public.chess_commit(jsonb) to service_role;

-- ─── 5. Horloge : drapeau tombé sans que personne ne réclame ────────
-- Le joueur au trait dont le temps est écoulé perd — sauf si l'adversaire
-- n'a plus que son roi : nulle (règle FIDE).
create function public.finalize_expired_chess_timeouts()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r        record;
  v_count  integer := 0;
  v_winner text;
  v_board  text;
begin
  for r in
    select g.id, g.current_turn, g.fen
      from public.chess_games g
      join public.matches m on m.id = g.match_id
     where g.status = 'active'
       and m.status::text = 'in_progress'
       and g.last_move_at + (
             coalesce(case when g.current_turn = 'white'
                           then g.white_clock_ms else g.black_clock_ms end, 0)
             || ' milliseconds')::interval < now()
  loop
    begin
      v_board := split_part(r.fen, ' ', 1);
      if r.current_turn = 'white' then
        v_winner := case when regexp_replace(v_board, '[^pnbrq]', '', 'g') = ''
                         then 'draw' else 'black' end;
      else
        v_winner := case when regexp_replace(v_board, '[^PNBRQ]', '', 'g') = ''
                         then 'draw' else 'white' end;
      end if;
      if (public.chess_finish(r.id, v_winner,
            case v_winner when 'draw' then 'timeout_insufficient' else 'timeout' end,
            null) ->> 'ok')::boolean then
        v_count := v_count + 1;
      end if;
    exception when others then
      raise warning 'chess timeout % : %', r.id, sqlerrm;
    end;
  end loop;
  return v_count;
end;
$$;
revoke all on function public.finalize_expired_chess_timeouts() from public, anon, authenticated;

select cron.schedule('finalize_chess_timeouts_minute', '* * * * *',
  'select public.finalize_expired_chess_timeouts()');

-- ─── 6. Les échecs suivent les mêmes chemins que les dames ──────────
-- a) Pas de forfait automatique « absence » : l'horloge in-app s'en charge.
do $do$
declare
  v_def text := replace(pg_get_functiondef(
    'public.auto_forfeit_stale_matches()'::regprocedure), E'\r', '');
  v_new text;
begin
  v_new := replace(v_def, $a$where c.game <> 'draughts'$a$,
                          $b$where c.game not in ('draughts', 'chess')$b$);
  if v_new = v_def then raise exception 'auto_forfeit : ancre jeu'; end if;
  execute v_new;
end;
$do$;

-- b) Pas de litige de score : le résultat vient du serveur.
do $do$
declare
  v_def text := replace(pg_get_functiondef(
    'public.flag_score_dispute(uuid)'::regprocedure), E'\r', '');
  v_new text;
begin
  v_new := replace(v_def, $a$c.game = 'draughts')$a$,
                          $b$c.game in ('draughts', 'chess'))$b$);
  if v_new = v_def then raise exception 'flag_score_dispute : ancre jeu'; end if;
  execute v_new;
end;
$do$;

-- c) Rejeu d'un match : les parties précédentes sont gardées sous un numéro
--    négatif, le n° 1 redevient libre.
do $do$
declare
  v_def text := replace(pg_get_functiondef(
    'public.replay_match(uuid,uuid,text,timestamptz)'::regprocedure), E'\r', '');
  v_new text;
begin
  v_new := replace(v_def, '  -- Rouvrir la compétition', $b$  update public.chess_games
     set status = case when status = 'active' then 'aborted' else status end,
         end_reason = case when status = 'active' then 'aborted' else end_reason end,
         game_number = (select least(min(g.game_number), 0)
                          from public.chess_games g
                         where g.match_id = p_match_id) - game_number
   where match_id = p_match_id and game_number > 0;

  -- Rouvrir la compétition$b$);
  if v_new = v_def then raise exception 'replay_match : ancre echecs'; end if;
  execute v_new;
end;
$do$;
