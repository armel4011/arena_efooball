-- ════════════════════════════════════════════════════════════════════
-- Élimination directe : programmation match par match + 1 024 joueurs
-- ════════════════════════════════════════════════════════════════════
-- 1) `try_schedule_next_round` : pour un match à élimination directe relié
--    à son match suivant (matches.next_match_id ou bracket_nodes), le match
--    suivant est programmé DÈS que ses matchs d'origine sont terminés, au
--    lieu d'attendre la fin du tour entier. Un match lent ou un litige ne
--    bloque plus que sa propre branche.
--      * 2 joueurs connus          → `scheduled` (fin du dernier match
--                                     d'origine + délai du tour, jamais
--                                     dans le passé) ;
--      * 1 seul joueur (l'autre    → walkover `completed` (comme avant) ;
--        match annulé, double absence)
--      * aucun joueur              → `cancelled` (comme avant).
--    Les poules, le championnat et tout match à élimination directe SANS
--    lien vers un match suivant gardent la règle historique « tour complet ».
--
-- 2) `generate_single_elim_bracket` : plafond relevé de 256 à 1 024 joueurs.
--    La définition en prod diffère de celle du dépôt (dérive connue) : on
--    modifie donc la définition EN PLACE (seule la borne change), avec
--    garde-fou si le texte attendu est introuvable.
-- ════════════════════════════════════════════════════════════════════

-- ─── 1a. Programmation d'un match à élimination directe s'il est prêt ───
create or replace function public._schedule_knockout_match_if_ready(
  p_target_id        uuid,
  p_interval_minutes integer
) returns void
  language plpgsql
  security definer
  set search_path to 'public'
as $$
declare
  v_target       record;
  v_open_feeders integer;
  v_last_done    timestamptz;
  v_comp_start   timestamptz;
begin
  -- Deux matchs d'origine terminés en même temps : une seule décision.
  perform pg_advisory_xact_lock(hashtext('ko_target:' || p_target_id::text));

  select * into v_target from matches where id = p_target_id;
  if not found or v_target.status::text <> 'pending' then
    return;
  end if;

  -- Matchs d'origine : gagnant (next_match_id / next_node_id) ou perdant
  -- (loser_next_node_id, petite finale) envoyé vers ce match.
  select count(*) filter (
           where f.status::text not in ('completed', 'forfeited', 'cancelled')),
         max(coalesce(f.finished_at, f.updated_at))
    into v_open_feeders, v_last_done
    from matches f
   where f.competition_id = v_target.competition_id
     and f.id <> p_target_id
     and (
           f.next_match_id = p_target_id
        or exists (select 1
                     from bracket_nodes bn
                     join bracket_nodes tn on tn.id = bn.next_node_id
                    where bn.match_id = f.id and tn.match_id = p_target_id)
        or exists (select 1
                     from bracket_nodes bn
                     join bracket_nodes tn on tn.id = bn.loser_next_node_id
                    where bn.match_id = f.id and tn.match_id = p_target_id)
         );

  if coalesce(v_open_feeders, 0) > 0 then
    return;
  end if;

  -- Jamais avant le début de la compétition (match alimenté par deux exemptions
  -- dès la génération du tableau).
  select start_date into v_comp_start from competitions where id = v_target.competition_id;

  if v_target.player1_id is not null and v_target.player2_id is not null then
    update matches
       set status       = 'scheduled'::match_status,
           scheduled_at = greatest(
                            greatest(coalesce(v_last_done, now()),
                                     coalesce(v_comp_start, now()))
                              + make_interval(mins => greatest(coalesce(p_interval_minutes, 0), 0)),
                            now()),
           updated_at   = now()
     where id = p_target_id
       and status::text = 'pending';
  elsif v_target.player1_id is not null or v_target.player2_id is not null then
    update matches
       set status      = 'completed'::match_status,
           winner_id   = coalesce(player1_id, player2_id),
           finished_at = now(),
           updated_at  = now()
     where id = p_target_id
       and status::text = 'pending'
       and winner_id is null;
  else
    update matches
       set status      = 'cancelled'::match_status,
           finished_at = now(),
           updated_at  = now()
     where id = p_target_id
       and status::text = 'pending';
  end if;
end;
$$;

revoke all on function public._schedule_knockout_match_if_ready(uuid, integer)
  from public, anon, authenticated;

-- ─── 1b. try_schedule_next_round ────────────────────────────────────────
create or replace function public.try_schedule_next_round(p_match_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $$
declare
  v_match            record;
  v_comp             record;
  v_remaining        integer;
  v_next_round       integer;
  v_last_finished    timestamptz;
  v_next_scheduled   timestamptz;
  v_interval_minutes integer;
  v_round_override   integer;
  v_targets          uuid[];
  v_candidate        uuid;
begin
  select * into v_match from matches where id = p_match_id;
  if not found or v_match.competition_id is null or v_match.round is null then
    return;
  end if;

  select * into v_comp from competitions where id = v_match.competition_id;
  if not found then return; end if;

  -- Délai après le tour courant (surcharge par tour si fournie).
  v_interval_minutes := v_comp.match_interval_minutes;
  if v_comp.round_intervals is not null and jsonb_typeof(v_comp.round_intervals) = 'array' then
    v_round_override := (v_comp.round_intervals -> (v_match.round - 1))::text::integer;
    if v_round_override is not null and v_round_override > 0 then
      v_interval_minutes := v_round_override;
    end if;
  end if;

  -- ═══ Élimination directe reliée : match par match ═══════════════════
  if public._is_knockout_match(v_match.id, v_match.group_id, v_match.phase_id) then
    select array_agg(distinct t) into v_targets
      from (
        select v_match.next_match_id as t
        union all
        select nn.match_id
          from bracket_nodes bn
          join bracket_nodes nn on nn.id = bn.next_node_id
         where bn.match_id = v_match.id
        union all
        select ln.match_id
          from bracket_nodes bn
          join bracket_nodes ln on ln.id = bn.loser_next_node_id
         where bn.match_id = v_match.id
      ) x
     where t is not null;

    if coalesce(array_length(v_targets, 1), 0) > 0 then
      -- Matchs suivants de ce match + matchs du tour suivant déjà complets
      -- (ex. deux exemptés au 1er tour : aucun de leurs matchs d'origine
      -- ne passe par un UPDATE, ils seraient sinon oubliés).
      for v_candidate in
        select distinct c
          from (
            select unnest(v_targets) as c
            union all
            select m.id
              from matches m
             where m.competition_id = v_match.competition_id
               and m.phase_id is not distinct from v_match.phase_id
               and m.round = v_match.round + 1
               and m.status::text = 'pending'
               and m.player1_id is not null
               and m.player2_id is not null
          ) y
      loop
        perform public._schedule_knockout_match_if_ready(v_candidate, v_interval_minutes);
      end loop;
      return;
    end if;
  end if;

  -- ═══ Règle historique : tour complet (poules, championnat, KO non relié) ═
  -- Sérialise les complétions concurrentes du MÊME round.
  perform pg_advisory_xact_lock(hashtext(v_match.competition_id::text), v_match.round);

  select count(*) into v_remaining
    from matches
   where competition_id = v_match.competition_id
     and round = v_match.round and phase_id is not distinct from v_match.phase_id
     and status::text not in ('completed', 'forfeited', 'cancelled');
  if v_remaining > 0 then return; end if;

  v_next_round := v_match.round + 1;

  if not exists (
    select 1 from matches
     where competition_id = v_match.competition_id and round = v_next_round
       and phase_id is not distinct from v_match.phase_id
  ) then
    return;
  end if;

  select max(coalesce(finished_at, updated_at)) into v_last_finished
    from matches
   where competition_id = v_match.competition_id and round = v_match.round
     and phase_id is not distinct from v_match.phase_id;

  v_next_scheduled := coalesce(v_last_finished, now())
                       + (v_interval_minutes || ' minutes')::interval;

  update matches
     set status       = 'scheduled'::match_status,
         scheduled_at = v_next_scheduled,
         updated_at   = now()
   where competition_id = v_match.competition_id
     and round          = v_next_round and phase_id is not distinct from v_match.phase_id
     and status::text   = 'pending'
     and player1_id is not null
     and player2_id is not null;

  update matches
     set status      = 'completed'::match_status,
         winner_id   = coalesce(player1_id, player2_id),
         finished_at = now(),
         updated_at  = now()
   where competition_id = v_match.competition_id
     and round          = v_next_round and phase_id is not distinct from v_match.phase_id
     and status::text   = 'pending'
     and winner_id is null
     and (
           (player1_id is not null and player2_id is null)
        or (player1_id is null and player2_id is not null)
         );

  update matches
     set status      = 'cancelled'::match_status,
         finished_at = now(),
         updated_at  = now()
   where competition_id = v_match.competition_id
     and phase_id is not distinct from v_match.phase_id
     and round        = v_next_round
     and status::text = 'pending'
     and player1_id is null and player2_id is null
     and public._is_knockout_match(id, group_id, phase_id);
end;
$$;

revoke all on function public.try_schedule_next_round(uuid)
  from public, anon, authenticated;

-- ─── 2. Plafond d'élimination directe : 256 → 1 024 joueurs ─────────────
do $$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.generate_single_elim_bracket(uuid)'::regprocedure);
  if position('v_player_count > 256' in v_def) = 0 then
    if position('v_player_count > 1024' in v_def) > 0 then
      return; -- déjà appliqué
    end if;
    raise exception 'generate_single_elim_bracket : borne 256 introuvable, migration à revoir';
  end if;
  v_def := replace(v_def, 'v_player_count > 256', 'v_player_count > 1024');
  v_def := replace(v_def, 'capped at 256 players', 'capped at 1024 players');
  execute v_def;
end;
$$;
