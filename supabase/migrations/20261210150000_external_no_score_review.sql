-- ════════════════════════════════════════════════════════════════════
-- Jeux externes : match joué sans aucun score déclaré → examen admin
-- ════════════════════════════════════════════════════════════════════
-- Audit compétitions du 2026-12-09, cas restant : les deux joueurs se sont
-- présentés (code envoyé, enregistrements lancés) puis personne n'a déclaré
-- de score. `auto_forfeit_stale_matches` ne tranche pas (les deux ont
-- joué) et `auto_finalize_external_scores` ne traite que les matchs ayant
-- au moins un score : le match restait « en cours » pour toujours.
--
-- `escalate_external_matches_without_score` (cron chaque minute) : passé
-- `no_score_review_minutes` (90 par défaut) après l'heure du match, sans
-- aucun score depuis le dernier rejeu → litige `no_score_declared` en revue
-- admin (verdict, rejeu ou annulation). Les absences sont déjà réglées plus
-- tôt par le forfait automatique (30 min).
-- ════════════════════════════════════════════════════════════════════

insert into public.app_config(key, value)
values ('no_score_review_minutes', '90'::jsonb)
on conflict (key) do nothing;

create or replace function public.escalate_external_matches_without_score()
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_delay_min int := greatest(coalesce(
    (select (value #>> '{}')::int from public.app_config
      where key = 'no_score_review_minutes'), 90), 45);
  v_m     record;
  v_count int := 0;
begin
  for v_m in
    select m.id, m.player1_id, m.player2_id, m.home_player_id
      from public.matches m
      join public.competitions c on c.id = m.competition_id
     where c.status = 'ongoing'
       and c.game not in ('draughts', 'chess')
       and m.player1_id is not null and m.player2_id is not null
       and m.scheduled_at is not null
       and m.scheduled_at + make_interval(mins => v_delay_min) < now()
       and m.status not in ('completed', 'cancelled', 'forfeited', 'disputed')
       and not exists (select 1 from public.match_events e
                        where e.match_id = m.id and e.type = 'score_submitted'
                          and (m.replayed_at is null or e.created_at > m.replayed_at))
       and not exists (select 1 from public.disputes d
                        where d.match_id = m.id
                          and d.status in ('open', 'bot_review', 'admin_review'))
     for update of m skip locked
  loop
    begin
      update public.matches set status = 'disputed', updated_at = now()
       where id = v_m.id;
      insert into public.disputes
        (match_id, opened_by, status, reason, escalation_level, evidence)
      values (v_m.id, coalesce(v_m.home_player_id, v_m.player1_id),
              'admin_review', 'no_score_declared', 3,
              jsonb_build_object('auto', true, 'delay_minutes', v_delay_min));
      v_count := v_count + 1;
    exception when others then
      raise warning 'escalate_external_matches_without_score % : %', v_m.id, sqlerrm;
    end;
  end loop;
  return v_count;
end;
$$;

revoke all on function public.escalate_external_matches_without_score()
  from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job
      where jobname = 'escalate_external_matches_without_score_minute';
    perform cron.schedule(
      'escalate_external_matches_without_score_minute',
      '* * * * *',
      $job$ select public.escalate_external_matches_without_score(); $job$
    );
  end if;
end;
$$;
