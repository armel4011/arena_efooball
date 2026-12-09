-- ════════════════════════════════════════════════════════════════════
-- Dames / échecs : forfait automatique quand la partie n'a jamais démarré
-- ════════════════════════════════════════════════════════════════════
-- `auto_forfeit_stale_matches` exclut volontairement les jeux joués dans
-- l'app (l'horloge de la partie s'en charge). Mais l'horloge n'existe
-- qu'une fois la partie créée par l'Edge Function `draughts-game` /
-- `chess-game`. Sans partie (adversaire absent, démarrage refusé), rien ne
-- débloquait le match : la compétition restait `ongoing` pour toujours
-- (incident « DOUCEUR » du 2026-12-08).
--
-- Règle, passé `scheduled_at` + `match_no_show_forfeit_minutes` (30 par
-- défaut, 10 minimum), si AUCUNE partie n'a été créée pour le match (depuis
-- son dernier rejeu) :
--   * un seul joueur est entré dans la salle (event `room_joined`) :
--     forfait, il gagne ;
--   * aucun des deux : match annulé ;
--   * les deux étaient là : litige `admin_review` (l'admin tranche ou fait
--     rejouer le match avec `replay_match`).
-- ════════════════════════════════════════════════════════════════════

create or replace function public.auto_forfeit_inapp_no_show()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_deadline_min int := coalesce(
    (select (value #>> '{}')::int from public.app_config
      where key = 'match_no_show_forfeit_minutes'), 30);
  v_m record;
  v_p1 boolean;
  v_p2 boolean;
  v_winner uuid;
  v_loser uuid;
  v_count int := 0;
begin
  v_deadline_min := greatest(v_deadline_min, 10);
  for v_m in
    select m.id, m.player1_id, m.player2_id, m.home_player_id, c.game,
           coalesce(m.replayed_at, '-infinity'::timestamptz) as since
      from public.matches m
      join public.competitions c on c.id = m.competition_id
     where c.game in ('draughts', 'chess') and c.status = 'ongoing'
       and m.scheduled_at is not null
       and m.player1_id is not null and m.player2_id is not null
       and m.scheduled_at + make_interval(mins => v_deadline_min) < now()
       and m.status not in ('completed', 'cancelled', 'forfeited', 'disputed')
       and not exists (select 1 from public.draughts_games g
                        where g.match_id = m.id and g.created_at > coalesce(m.replayed_at, '-infinity'::timestamptz))
       and not exists (select 1 from public.chess_games g
                        where g.match_id = m.id and g.created_at > coalesce(m.replayed_at, '-infinity'::timestamptz))
     for update of m skip locked
  loop
    begin
      v_p1 := exists (select 1 from public.match_events e
                       where e.match_id = v_m.id and e.type = 'room_joined'
                         and e.created_by = v_m.player1_id and e.created_at > v_m.since);
      v_p2 := exists (select 1 from public.match_events e
                       where e.match_id = v_m.id and e.type = 'room_joined'
                         and e.created_by = v_m.player2_id and e.created_at > v_m.since);

      if v_p1 <> v_p2 then
        v_winner := case when v_p1 then v_m.player1_id else v_m.player2_id end;
        v_loser := case when v_p1 then v_m.player2_id else v_m.player1_id end;
        update public.matches
           set status = 'forfeited', winner_id = v_winner, finished_at = now()
         where id = v_m.id;
        insert into public.match_events (match_id, type, created_by, payload)
        values (v_m.id, 'forfeit', v_winner,
                jsonb_build_object('opponent_id', v_loser,
                                   'reason', 'auto_timeout_no_show', 'auto', true));
      elsif not v_p1 then
        update public.matches set status = 'cancelled', finished_at = now()
         where id = v_m.id;
        insert into public.match_events (match_id, type, created_by, payload)
        values (v_m.id, 'forfeit', null,
                jsonb_build_object('reason', 'auto_timeout_double_no_show', 'auto', true));
      else
        -- Les deux joueurs sont venus mais la partie n'a jamais été créée :
        -- personne n'est fautif, l'admin tranche ou fait rejouer.
        update public.matches set status = 'disputed' where id = v_m.id;
        if not exists (select 1 from public.disputes d
                        where d.match_id = v_m.id
                          and d.status in ('open', 'bot_review', 'admin_review')) then
          insert into public.disputes
            (match_id, opened_by, status, reason, escalation_level, evidence)
          values (v_m.id, coalesce(v_m.home_player_id, v_m.player1_id),
                  'admin_review', 'inapp_game_not_started', 3,
                  jsonb_build_object('game', v_m.game, 'auto', true));
        end if;
      end if;
      v_count := v_count + 1;
    exception when others then
      raise warning 'auto_forfeit_inapp_no_show % : %', v_m.id, sqlerrm;
    end;
  end loop;
  return v_count;
end;
$$;

revoke all on function public.auto_forfeit_inapp_no_show()
  from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job
      where jobname = 'auto_forfeit_inapp_no_show_minute';
    perform cron.schedule(
      'auto_forfeit_inapp_no_show_minute',
      '* * * * *',
      $job$ select public.auto_forfeit_inapp_no_show(); $job$
    );
  end if;
end;
$$;
