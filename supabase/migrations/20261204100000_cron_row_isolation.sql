-- ════════════════════════════════════════════════════════════════════
-- ARENA — Tâches planifiées : une ligne en erreur ne bloque plus le lot
-- ════════════════════════════════════════════════════════════════════
-- auto_forfeit_stale_matches, finalize_expired_chess_timeouts et
-- finalize_expired_draughts_timeouts isolent déjà chaque ligne. Restaient
-- _dispatch_match_reminders (chaque minute) et _retry_unsent_notifications
-- (toutes les 5 min) : une seule erreur annulait toute la transaction, donc
-- tous les rappels / relances de la minute. Chaque match / notification est
-- désormais traité dans son propre sous-bloc ; l'erreur est journalisée
-- (WARNING) et les autres lignes passent. Comportement inchangé sinon.
-- ════════════════════════════════════════════════════════════════════

create or replace function public._dispatch_match_reminders()
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  rec record;
  reminder_kind text;
  minutes_before int;
  title_text text;
  body_text text;
  notif_type text;
  notif_data jsonb;
begin
  for reminder_kind, minutes_before, title_text, notif_type in
    select * from (values
      ('t60', 60, 'Match dans 1h',     'match_reminder'),
      ('t30', 30, 'Match dans 30 min', 'match_reminder'),
      ('t10', 10, 'Match dans 10 min', 'match_reminder'),
      ('t5',   5, 'MATCH DANS 5 MIN',  'call_invite')
    ) as v(kind, mins, title, ntype)
  loop
    -- Fenêtre [now + N min, now + N min + 1 min[ ; le registre
    -- match_reminders_sent garantit l'idempotence.
    for rec in
      select
        m.id              as match_id,
        m.player1_id,
        m.player2_id,
        m.scheduled_at,
        m.competition_id,
        p1.username       as p1_name,
        p2.username       as p2_name
      from public.matches m
      left join public.profiles p1 on p1.id = m.player1_id
      left join public.profiles p2 on p2.id = m.player2_id
      where m.status in ('scheduled', 'ready')
        and m.player1_id is not null
        and m.player2_id is not null
        and m.scheduled_at >= now() + make_interval(mins => minutes_before)
        and m.scheduled_at <  now() + make_interval(mins => minutes_before + 1)
    loop
      begin
        -- Joueur 1
        body_text := 'Adversaire : ' || coalesce(rec.p2_name, '?');
        if reminder_kind = 't5' then
          notif_data := jsonb_build_object(
            'call_id', rec.match_id::text,
            'caller_name', title_text,
            'scope', 'match_reminder',
            'scope_id', rec.match_id::text,
            'caller_id', coalesce(rec.player2_id::text, ''),
            'route', '/match/' || rec.match_id::text
          );
        else
          notif_data := jsonb_build_object(
            'match_id', rec.match_id::text,
            'route', '/match/' || rec.match_id::text
          );
        end if;

        insert into public.match_reminders_sent (match_id, player_id, kind)
        values (rec.match_id, rec.player1_id, reminder_kind)
        on conflict do nothing;

        if found then
          insert into public.notifications (user_id, type, title, body, data)
          values (rec.player1_id, notif_type, title_text, body_text, notif_data);
        end if;

        -- Joueur 2 (adversaire = joueur 1)
        body_text := 'Adversaire : ' || coalesce(rec.p1_name, '?');
        if reminder_kind = 't5' then
          notif_data := jsonb_build_object(
            'call_id', rec.match_id::text,
            'caller_name', title_text,
            'scope', 'match_reminder',
            'scope_id', rec.match_id::text,
            'caller_id', coalesce(rec.player1_id::text, ''),
            'route', '/match/' || rec.match_id::text
          );
        else
          notif_data := jsonb_build_object(
            'match_id', rec.match_id::text,
            'route', '/match/' || rec.match_id::text
          );
        end if;

        insert into public.match_reminders_sent (match_id, player_id, kind)
        values (rec.match_id, rec.player2_id, reminder_kind)
        on conflict do nothing;

        if found then
          insert into public.notifications (user_id, type, title, body, data)
          values (rec.player2_id, notif_type, title_text, body_text, notif_data);
        end if;
      exception when others then
        raise warning 'match reminder % (%) : %', rec.match_id, reminder_kind, sqlerrm;
      end;
    end loop;
  end loop;
end;
$function$;

create or replace function public._retry_unsent_notifications()
returns integer
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  v_n integer := 0;
  r   record;
begin
  for r in
    select n.* from public.notifications n
      join public.profiles p on p.id = n.user_id and p.fcm_token is not null
     where n.sent_at is null and n.push_attempts < 3
       and n.type <> 'call_invite'
       and n.created_at between now() - interval '1 hour' and now() - interval '2 minutes'
     order by n.created_at
     limit 100
     for update of n skip locked
  loop
    begin
      update public.notifications set push_attempts = push_attempts + 1 where id = r.id;
      perform net.http_post(
        url := 'https://mamfuexzadeejtjrtzrq.supabase.co/functions/v1/dispatch_notification',
        body := jsonb_build_object('type', 'INSERT', 'table', 'notifications',
          'schema', 'public', 'record', jsonb_build_object('id', r.id), 'old_record', null),
        headers := jsonb_build_object('Content-Type', 'application/json',
          'Authorization', 'Bearer ' || coalesce(public._webhook_secret(), '')),
        timeout_milliseconds := 15000);
      v_n := v_n + 1;
    exception when others then
      raise warning 'retry notification % : %', r.id, sqlerrm;
    end;
  end loop;
  return v_n;
end;
$function$;

revoke all on function public._dispatch_match_reminders() from public, anon, authenticated;
revoke all on function public._retry_unsent_notifications() from public, anon, authenticated;
