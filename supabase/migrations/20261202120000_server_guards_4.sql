-- Gardes serveur, lot B : dames atomiques, comptes, notifications, modération.

-- ═══ 1. DAMES : un coup = une seule transaction ═════════════════════
create function public.draughts_finish(p_game_id uuid, p_winner text, p_by uuid)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_match  public.matches;
  v_game   public.draughts_games;
  v_winner uuid;
begin
  if p_winner not in ('white', 'black', 'draw') then
    raise exception 'Issue inconnue' using errcode = '22023';
  end if;
  -- Toujours le match puis la partie : pas d'interblocage avec les tâches planifiées.
  select m.* into v_match from public.matches m
    join public.draughts_games g on g.match_id = m.id
   where g.id = p_game_id for update of m;
  select * into v_game from public.draughts_games where id = p_game_id for update;
  if v_game.id is null or v_game.status <> 'active' or v_match.status::text <> 'in_progress' then
    return false;
  end if;
  v_winner := case p_winner when 'white' then v_game.white_id
                            when 'black' then v_game.black_id end;
  update public.draughts_games
     set status = case p_winner when 'draw' then 'draw' else p_winner || '_won' end,
         updated_at = now()
   where id = p_game_id;
  update public.matches
     set status = 'completed', winner_id = v_winner, finished_at = now(),
         score1 = case when v_winner = player1_id then 1 else 0 end,
         score2 = case when v_winner = player2_id then 1 else 0 end
   where id = v_match.id;
  insert into public.match_events (match_id, type, created_by, payload)
  select id, 'score_validated', p_by,
         jsonb_build_object('via', 'draughts', 'winner_id', winner_id,
                            'score1', score1, 'score2', score2)
    from public.matches where id = v_match.id;
  return true;
end;
$$;

-- p : game_id, ply, player_id, move, fen, parent_hash, turn, sterile, endgame,
--     positions, white_ms, black_ms, result, initial_fen, clock_ms.
create function public.draughts_commit(p jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_match  public.matches;
  v_game   public.draughts_games;
  v_new    public.draughts_games;
  v_result text := p ->> 'result';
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
revoke all on function public.draughts_finish(uuid, text, uuid) from public, anon, authenticated;
revoke all on function public.draughts_commit(jsonb) from public, anon, authenticated;
grant execute on function public.draughts_finish(uuid, text, uuid) to service_role;
grant execute on function public.draughts_commit(jsonb) to service_role;

-- ═══ 2. COMPTES ═════════════════════════════════════════════════════
-- Un joueur demande la suppression de SON compte ; jamais avec de l'argent en
-- attente (paiement, remboursement ou gain).
create function public.request_account_deletion(p_reason text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid();
begin
  if not exists (select 1 from public.profiles
                  where id = v_uid and role::text = 'player' and deleted_at is null) then
    raise exception 'Suppression reservee aux comptes joueur actifs' using errcode = '42501';
  end if;
  if exists (select 1 from public.payments where user_id = v_uid
              and status in ('pending', 'processing', 'awaiting_admin', 'refund_pending'))
     or exists (select 1 from public.payouts where user_id = v_uid
              and status in ('pending_admin_validation', 'validated', 'processing')) then
    raise exception 'Un paiement, un remboursement ou un gain est en attente'
      using errcode = 'AR002';
  end if;
  update public.profiles
     set deleted_at = now(), account_deletion_requested_at = now(),
         account_deletion_reason = left(nullif(trim(p_reason), ''), 500),
         is_active = false, fcm_token = null, voip_token = null
   where id = v_uid;
end;
$$;
revoke all on function public.request_account_deletion(text) from public, anon;
grant execute on function public.request_account_deletion(text) to authenticated;

-- Fichiers personnels d'un compte, tous compartiments confondus.
create function public.personal_storage_objects(p_user_id uuid)
returns table (bucket text, path text)
language sql stable security definer set search_path = public, pg_temp as $$
  select o.bucket_id, o.name from storage.objects o
   where (o.bucket_id in ('match-recordings', 'match-proofs', 'payment-proofs')
          and split_part(o.name, '/', 2) = p_user_id::text)
      or (o.bucket_id = 'avatars' and split_part(o.name, '/', 1) = p_user_id::text)
      or (o.bucket_id = 'chat-media' and o.owner_id = p_user_id::text);
$$;
revoke all on function public.personal_storage_objects(uuid) from public, anon, authenticated;
grant execute on function public.personal_storage_objects(uuid) to service_role;

create or replace function public.anonymize_deleted_account(p_user_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_tag text := left(replace(p_user_id::text, '-', ''), 16);
begin
  update public.payments set payer_phone = null, proof_path = null
   where user_id = p_user_id;
  update public.payouts set payee_phone = null where user_id = p_user_id;
  update public.chat_messages
     set content = '[supprimé]', media_url = null, media_type = null,
         deleted_at = coalesce(deleted_at, now())
   where sender_id = p_user_id;
  delete from public.admin_chat_messages where recipient_id = p_user_id;
  delete from public.stream_comments where author_id = p_user_id;
  delete from public.notifications where user_id = p_user_id;
  delete from public.friendships where p_user_id in (requester_id, addressee_id);
  delete from public.calls where p_user_id in (caller_id, callee_id);
  update public.disputes set reason = '[supprimé]' where opened_by = p_user_id;
  update public.reintegration_requests set message = '[supprimé]' where user_id = p_user_id;
  update public.anti_cheat_events set data = data - 'original_excerpt' - 'words'
   where profile_id = p_user_id and data is not null;

  -- Identité de connexion : l'API d'administration fusionne les métadonnées au
  -- lieu de les effacer, et garde les identités Google.
  update auth.users set raw_user_meta_data = '{}'::jsonb where id = p_user_id;
  delete from auth.identities where user_id = p_user_id;

  -- En dernier : c'est ce qui marque le compte comme traité.
  update public.profiles set
    username                = 'del_' || v_tag,
    email                   = p_user_id::text || '@deleted.invalid',
    whatsapp_number         = null,
    whatsapp_group_id       = null,
    whatsapp_group_joined_at = null,
    fcm_token               = null,
    voip_token              = null,
    device_id               = null,
    birth_date              = null,
    avatar_url              = null,
    game_interests          = null,
    auth_provider_id        = null,
    referral_code           = 'DEL' || upper(v_tag),
    referred_by             = null,
    account_deletion_reason = null,
    totp_secret             = null,
    totp_enabled            = false,
    backup_codes            = '[]'::jsonb,
    last_seen_at            = null,
    anonymized_at           = now()
  where id = p_user_id and anonymized_at is null;
end;
$$;
revoke all on function public.anonymize_deleted_account(uuid) from public, anon, authenticated;
grant execute on function public.anonymize_deleted_account(uuid) to service_role;

-- ═══ 3. NOTIFICATIONS : jusqu'à 3 nouvelles tentatives ══════════════
alter table public.notifications add column push_attempts smallint not null default 0;

-- Un appel ou une alarme périmés ne se rejouent pas.
create function public._retry_unsent_notifications()
returns integer language plpgsql security definer set search_path = public, extensions as $$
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
    update public.notifications set push_attempts = push_attempts + 1 where id = r.id;
    perform net.http_post(
      url := 'https://mamfuexzadeejtjrtzrq.supabase.co/functions/v1/dispatch_notification',
      body := jsonb_build_object('type', 'INSERT', 'table', 'notifications',
        'schema', 'public', 'record', jsonb_build_object('id', r.id), 'old_record', null),
      headers := jsonb_build_object('Content-Type', 'application/json',
        'Authorization', 'Bearer ' || coalesce(public._webhook_secret(), '')),
      timeout_milliseconds := 15000);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke all on function public._retry_unsent_notifications() from public, anon, authenticated;
select cron.schedule('retry_unsent_notifications_5min', '*/5 * * * *',
  'select public._retry_unsent_notifications()');

-- ═══ 4. DIVERS ══════════════════════════════════════════════════════
-- Les abus du chat étaient refusés par la contrainte, donc jamais enregistrés.
alter table public.anti_cheat_events drop constraint anti_cheat_events_type_check;
alter table public.anti_cheat_events add constraint anti_cheat_events_type_check
  check (type in ('window_focus_lost', 'recording_interrupted', 'overlay_disabled',
    'app_killed', 'screen_off', 'suspicious_input', 'duplicate_account_attempt',
    'totp_lockout', 'chat_abuse'));

-- Clonage : dans son pays, pays et 3e place recopiés ; cagnotte → super-admin.
do $do$
declare
  v_def text := replace(pg_get_functiondef(
    'public.regenerate_competition(uuid)'::regprocedure), E'\r', '');
  v_new text;
begin
  v_new := replace(v_def, '  IF v_src.status <> ''completed'' THEN', $b$  IF NOT public.admin_can_country(auth.uid(), v_src.country_code) THEN
    RAISE EXCEPTION 'Compte non autorise sur ce pays' USING ERRCODE = '42501';
  END IF;
  IF public.competition_has_prize(v_src.id) AND NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'Competition a cagnotte : clonage reserve au super-admin' USING ERRCODE = '42501';
  END IF;
  IF v_src.status <> 'completed' THEN$b$);
  if v_new = v_def then raise exception 'regenerate : ancre statut'; end if;
  v_def := v_new;
  v_new := replace(v_def, 'referral_activity_mode, android_store_url, ios_store_url',
    'referral_activity_mode, android_store_url, ios_store_url, country_code, third_place_match');
  if v_new = v_def then raise exception 'regenerate : ancre colonnes'; end if;
  v_def := v_new;
  v_new := replace(v_def, 'v_src.android_store_url, v_src.ios_store_url',
    'v_src.android_store_url, v_src.ios_store_url, v_src.country_code, v_src.third_place_match');
  if v_new = v_def then raise exception 'regenerate : ancre valeurs'; end if;
  execute v_new;
end;
$do$;

-- Preuves : un joueur en ajoute, il ne les supprime ni ne les remplace une fois le
-- match terminé ou en litige. Le stockage peut refuser (propriétaire du schéma).
do $do$
begin
  drop policy if exists match_proofs_owner_delete on storage.objects;
  alter policy match_proofs_owner_update on storage.objects using (
    bucket_id = 'match-proofs'
    and (auth.uid())::text = (storage.foldername(name))[2]
    and exists (select 1 from public.matches m
                 where m.id::text = (storage.foldername(name))[1]
                   and m.status::text in ('pending', 'scheduled', 'ready', 'in_progress')));
exception when insufficient_privilege then
  raise notice 'politiques match-proofs non modifiees (privileges)';
end;
$do$;
