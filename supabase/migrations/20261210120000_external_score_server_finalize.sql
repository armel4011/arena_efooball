-- ════════════════════════════════════════════════════════════════════
-- Jeux externes : validation du score côté serveur + délai de grâce preuve
-- ════════════════════════════════════════════════════════════════════
-- Audit compétitions du 2026-12-09 :
--   * P0 : en compétition à prix, `finalize_match_score` ouvrait un litige
--     `proof_missing` dès que les deux scores concordaient, alors que la
--     preuve du vainqueur n'est scellée qu'APRÈS l'arrêt de l'enregistrement
--     (transcodage, hachage, envoi). Course perdue presque à chaque fois.
--   * P1 : la validation n'avait lieu que si l'un des joueurs avait l'écran
--     de la salle ouvert. Sinon le match restait `in_progress` pour toujours.
--   * P1 : le forfait automatique ne tranchait rien quand un seul score était
--     déclaré ou quand les scores divergeaient.
--
-- Changements :
--   1. `_finalize_match_core` : logique commune de finalisation (sans contrôle
--      d'appelant). Si le vainqueur d'un match à prix n'a pas encore scellé sa
--      preuve, on ATTEND `proof_commit_grace_minutes` (10 par défaut) après la
--      dernière déclaration de score avant d'appliquer la porte preuve.
--   2. `finalize_match_score` (appelé par l'app) délègue au cœur. Pendant le
--      délai de grâce il ne fait rien (le match reste en cours) au lieu
--      d'ouvrir un litige.
--   3. `auto_finalize_external_scores` (cron chaque minute) :
--        - scores concordants → finalisation (même règle, délai compris) ;
--        - scores divergents depuis 2 min → litige « Désaccord sur le score »
--          (comme `flag_score_dispute`) ;
--        - un seul score, l'autre joueur muet `score_missing_minutes` (20 par
--          défaut) après cette déclaration ET le délai de forfait du match
--          écoulé → litige `score_missing` en revue admin.
-- ════════════════════════════════════════════════════════════════════

insert into public.app_config(key, value)
values ('proof_commit_grace_minutes', '10'::jsonb),
       ('score_missing_minutes', '20'::jsonb)
on conflict (key) do nothing;

-- ─── 1. Cœur de finalisation ─────────────────────────────────────────
-- Retour : 'completed' | 'awaiting_proof' | 'proof_dispute' | 'incomplete'
--          | 'mismatch'. Ne lève pas d'exception pour les cas métier : à
--          l'appelant de décider. Le match doit être verrouillé par l'appelant.
create or replace function public._finalize_match_core(
  p_match_id uuid,
  p_actor    uuid,
  p_via      text
)
returns text
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_p1           uuid;
  v_p2           uuid;
  v_competition  uuid;
  v_replayed_at  timestamptz;
  v_pa           jsonb;
  v_pb           jsonb;
  v_ta           timestamptz;
  v_tb           timestamptz;
  v_s1           int;
  v_s2           int;
  v_via_pen      boolean;
  v_pen1         int;
  v_pen2         int;
  v_winner       uuid;
  v_has_commit   boolean;
  v_cap_status   text;
  v_cap_note     text;
  v_enforced     boolean;
  v_grace_min    int;
begin
  select player1_id, player2_id, competition_id, replayed_at
    into v_p1, v_p2, v_competition, v_replayed_at
    from public.matches
    where id = p_match_id;

  select payload, created_at into v_pa, v_ta
    from public.match_events
    where match_id = p_match_id and type = 'score_submitted' and created_by = v_p1
      and (v_replayed_at is null or created_at > v_replayed_at)
    order by created_at desc limit 1;

  select payload, created_at into v_pb, v_tb
    from public.match_events
    where match_id = p_match_id and type = 'score_submitted' and created_by = v_p2
      and (v_replayed_at is null or created_at > v_replayed_at)
    order by created_at desc limit 1;

  if v_pa is null or v_pb is null then
    return 'incomplete';
  end if;

  v_s1      := (v_pa->>'score1')::int;
  v_s2      := (v_pa->>'score2')::int;
  v_via_pen := coalesce((v_pa->>'via_penalties')::boolean, false);
  v_pen1    := (v_pa->>'penalty1')::int;
  v_pen2    := (v_pa->>'penalty2')::int;

  if v_s1 is distinct from (v_pb->>'score1')::int
     or v_s2 is distinct from (v_pb->>'score2')::int
     or v_via_pen is distinct from coalesce((v_pb->>'via_penalties')::boolean, false)
     or (v_via_pen and (v_pen1 is distinct from (v_pb->>'penalty1')::int
                        or v_pen2 is distinct from (v_pb->>'penalty2')::int))
  then
    return 'mismatch';
  end if;

  if v_via_pen and v_pen1 is not null and v_pen2 is not null then
    v_winner := case when v_pen1 > v_pen2 then v_p1
                     when v_pen2 > v_pen1 then v_p2
                     else null end;
  else
    v_winner := case when v_s1 > v_s2 then v_p1
                     when v_s2 > v_s1 then v_p2
                     else null end;
  end if;

  if v_winner is not null and public.competition_has_prize(v_competition) then
    select exists (
      select 1 from public.streams s
      where s.match_id = p_match_id
        and s.player_id = v_winner
        and s.proof_committed_at is not null
    ) into v_has_commit;

    if not v_has_commit then
      -- Délai de grâce : la preuve est scellée après l'arrêt de la capture.
      v_grace_min := greatest(coalesce(
        (select (value #>> '{}')::int from public.app_config
          where key = 'proof_commit_grace_minutes'), 10), 0);
      if greatest(v_ta, v_tb) + make_interval(mins => v_grace_min) > now() then
        return 'awaiting_proof';
      end if;

      select s.capture_status, s.capture_note
        into v_cap_status, v_cap_note
        from public.streams s
        where s.match_id = p_match_id
          and s.player_id = v_winner
          and s.capture_status is not null
        order by s.started_at desc nulls last
        limit 1;

      insert into public.match_events (match_id, type, created_by, payload)
      values (
        p_match_id, 'proof_missing', p_actor,
        jsonb_build_object(
          'winner_id', v_winner,
          'capture_status', coalesce(v_cap_status, 'missing'),
          'capture_note', v_cap_note,
          'score1', v_s1, 'score2', v_s2
        )
      );

      select coalesce(
        (select (value #>> '{}')::boolean
           from public.app_config where key = 'proof_gate_enforced'),
        false)
        into v_enforced;

      if v_enforced then
        update public.matches set status = 'disputed' where id = p_match_id;

        if not exists (
          select 1 from public.disputes d
          where d.match_id = p_match_id
            and d.status in ('open', 'bot_review', 'admin_review')
        ) then
          insert into public.disputes
            (match_id, opened_by, status, reason, escalation_level, evidence)
          values (
            p_match_id, coalesce(p_actor, v_winner), 'admin_review', 'proof_missing', 3,
            jsonb_build_object(
              'winner_id', v_winner,
              'capture_status', coalesce(v_cap_status, 'missing'),
              'score1', v_s1, 'score2', v_s2
            )
          );
        end if;

        return 'proof_dispute';
      end if;
    end if;
  end if;

  update public.matches
    set score1      = v_s1,
        score2      = v_s2,
        winner_id   = v_winner,
        status      = 'completed',
        finished_at = now()
    where id = p_match_id;

  -- Referme un litige « désaccord de score » (ligne 'open') : scores concordants.
  update public.disputes
     set status = 'resolved', resolved_at = now(),
         resolution = 'auto_scores_concordants'
   where match_id = p_match_id
     and status = 'open';

  insert into public.match_events (match_id, type, created_by, payload)
  values (
    p_match_id, 'score_validated', p_actor,
    jsonb_build_object('score1', v_s1, 'score2', v_s2,
                       'winner_id', v_winner, 'via', p_via)
  );
  return 'completed';
end;
$$;

revoke all on function public._finalize_match_core(uuid, uuid, text)
  from public, anon, authenticated;

-- ─── 2. RPC appelée par l'app ────────────────────────────────────────
create or replace function public.finalize_match_score(p_match_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_uid     uuid := auth.uid();
  v_p1      uuid;
  v_p2      uuid;
  v_status  public.match_status;
  v_result  text;
begin
  select player1_id, player2_id, status
    into v_p1, v_p2, v_status
    from public.matches
    where id = p_match_id
    for update;

  if not found then
    raise exception 'Match introuvable' using errcode = 'P0002';
  end if;

  if v_uid is null or (v_uid is distinct from v_p1 and v_uid is distinct from v_p2) then
    raise exception 'Seul un joueur du match peut finaliser le score'
      using errcode = '42501';
  end if;

  if v_status in ('completed', 'cancelled', 'forfeited') then
    raise exception 'Ce match est deja finalise (statut %)', v_status
      using errcode = '42501';
  end if;

  -- 'disputed' bloqué UNIQUEMENT sous revue formelle (preuve / arbitrage).
  if v_status = 'disputed' and exists (
    select 1 from public.disputes d
    where d.match_id = p_match_id
      and d.status in ('bot_review', 'admin_review')
  ) then
    raise exception 'Match sous revue d''arbitrage — resolution reservee au super-admin (resolve_dispute)'
      using errcode = '42501';
  end if;

  v_result := public._finalize_match_core(p_match_id, v_uid, 'mutual_agreement');

  if v_result = 'incomplete' then
    raise exception 'Finalisation impossible : les deux joueurs doivent avoir soumis un score'
      using errcode = '22023';
  elsif v_result = 'mismatch' then
    raise exception 'Finalisation impossible : les scores soumis par les deux joueurs ne concordent pas'
      using errcode = '22023';
  end if;
  -- 'awaiting_proof' : rien à faire, le serveur finalisera à l'arrivée de la
  -- preuve ou à la fin du délai de grâce (auto_finalize_external_scores).
end;
$$;

comment on function public.finalize_match_score(uuid) is
  'Finalise un match sur accord mutuel des deux joueurs (soumissions postérieures '
  'au dernier rejeu). Match à prix sans preuve scellée du vainqueur : attend '
  'proof_commit_grace_minutes avant la porte preuve.';

-- ─── 3. Validation serveur (cron) ────────────────────────────────────
create or replace function public.auto_finalize_external_scores()
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_deadline_min int := greatest(coalesce(
    (select (value #>> '{}')::int from public.app_config
      where key = 'match_no_show_forfeit_minutes'), 30), 10);
  v_missing_min  int := greatest(coalesce(
    (select (value #>> '{}')::int from public.app_config
      where key = 'score_missing_minutes'), 20), 5);
  v_m      record;
  v_ta     timestamptz;
  v_tb     timestamptz;
  v_result text;
  v_count  int := 0;
begin
  for v_m in
    select m.id, m.player1_id, m.player2_id, m.status, m.scheduled_at,
           m.replayed_at
      from public.matches m
      join public.competitions c on c.id = m.competition_id
     where c.status = 'ongoing'
       and c.game not in ('draughts', 'chess')
       and m.player1_id is not null and m.player2_id is not null
       and m.status not in ('completed', 'cancelled', 'forfeited')
       and not exists (select 1 from public.disputes d
                        where d.match_id = m.id
                          and d.status in ('bot_review', 'admin_review'))
       and exists (select 1 from public.match_events e
                    where e.match_id = m.id and e.type = 'score_submitted'
                      and (m.replayed_at is null or e.created_at > m.replayed_at))
     for update of m skip locked
  loop
    begin
      select max(created_at) into v_ta from public.match_events
       where match_id = v_m.id and type = 'score_submitted'
         and created_by = v_m.player1_id
         and (v_m.replayed_at is null or created_at > v_m.replayed_at);
      select max(created_at) into v_tb from public.match_events
       where match_id = v_m.id and type = 'score_submitted'
         and created_by = v_m.player2_id
         and (v_m.replayed_at is null or created_at > v_m.replayed_at);

      if v_ta is not null and v_tb is not null then
        v_result := public._finalize_match_core(v_m.id, null, 'server_auto');
        if v_result in ('completed', 'proof_dispute') then
          v_count := v_count + 1;
        elsif v_result = 'mismatch' and v_m.status <> 'disputed'
              and greatest(v_ta, v_tb) < now() - interval '2 minutes' then
          -- Même effet que flag_score_dispute (litige ouvert, joueurs avertis).
          update public.matches set status = 'disputed' where id = v_m.id;
          if not exists (select 1 from public.disputes d
                          where d.match_id = v_m.id
                            and d.status in ('open', 'bot_review', 'admin_review')) then
            insert into public.disputes (match_id, opened_by, status, reason, escalation_level)
            values (v_m.id,
                    case when v_ta >= v_tb then v_m.player1_id else v_m.player2_id end,
                    'open', 'Désaccord sur le score', 0);
          end if;
          v_count := v_count + 1;
        end if;
      elsif v_m.status <> 'disputed'
            and coalesce(v_ta, v_tb) < now() - make_interval(mins => v_missing_min)
            and (v_m.scheduled_at is null
                 or v_m.scheduled_at + make_interval(mins => v_deadline_min) < now()) then
        -- Un seul score déclaré, l'autre joueur ne répond plus : l'admin tranche
        -- (attribuer la victoire au seul déclarant récompenserait un faux score).
        update public.matches set status = 'disputed' where id = v_m.id;
        if not exists (select 1 from public.disputes d
                        where d.match_id = v_m.id
                          and d.status in ('open', 'bot_review', 'admin_review')) then
          insert into public.disputes
            (match_id, opened_by, status, reason, escalation_level, evidence)
          values (v_m.id,
                  case when v_ta is not null then v_m.player1_id else v_m.player2_id end,
                  'admin_review', 'score_missing', 3,
                  jsonb_build_object('auto', true,
                    'declared_by', case when v_ta is not null then v_m.player1_id
                                        else v_m.player2_id end));
        else
          update public.disputes
             set status = 'admin_review', escalation_level = greatest(escalation_level, 3)
           where match_id = v_m.id and status = 'open';
        end if;
        v_count := v_count + 1;
      end if;
    exception when others then
      raise warning 'auto_finalize_external_scores % : %', v_m.id, sqlerrm;
    end;
  end loop;
  return v_count;
end;
$$;

revoke all on function public.auto_finalize_external_scores()
  from public, anon, authenticated;

-- ─── 4. Preuve scellée → validation immédiate ───────────────────────
-- Sans attendre le passage du cron : dès que la preuve du vainqueur arrive
-- (anticheat-commit), un match aux scores concordants est validé.
create or replace function public._finalize_on_proof_commit()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  if new.proof_committed_at is not null and old.proof_committed_at is null then
    begin
      perform 1
        from public.matches m
        join public.competitions c on c.id = m.competition_id
       where m.id = new.match_id
         and c.game not in ('draughts', 'chess')
         and m.status not in ('completed', 'cancelled', 'forfeited')
         and not exists (select 1 from public.disputes d
                          where d.match_id = m.id
                            and d.status in ('bot_review', 'admin_review'))
       for update of m;
      if found then
        perform public._finalize_match_core(new.match_id, null, 'server_auto');
      end if;
    exception when others then
      raise warning '_finalize_on_proof_commit % : %', new.match_id, sqlerrm;
    end;
  end if;
  return new;
end;
$$;

revoke all on function public._finalize_on_proof_commit()
  from public, anon, authenticated;

drop trigger if exists trg_streams_finalize_on_proof_commit on public.streams;
create trigger trg_streams_finalize_on_proof_commit
  after update of proof_committed_at on public.streams
  for each row execute function public._finalize_on_proof_commit();

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job
      where jobname = 'auto_finalize_external_scores_minute';
    perform cron.schedule(
      'auto_finalize_external_scores_minute',
      '* * * * *',
      $job$ select public.auto_finalize_external_scores(); $job$
    );
  end if;
end;
$$;
