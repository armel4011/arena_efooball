-- Gardes serveur : matchs, parties de dames, profils.
--
-- Principe : une LISTE BLANCHE de ce qu'un joueur peut écrire, et non une liste
-- de colonnes interdites — toute nouvelle colonne est fermée par défaut.

-- ─── 1. matches : ce qu'un joueur peut écrire ───────────────────────
create or replace function public.guard_matches_player_whitelist()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_uid      uuid := (select auth.uid());
  v_writable constant text[] := array[
    'status', 'started_at', 'room_code', 'updated_at',
    'player1_team_name', 'player2_team_name',
    'player1_ready', 'player2_ready'];
begin
  -- Admins, service_role et fonctions DEFINER ne sont pas concernés.
  if current_user not in ('authenticated', 'anon') or public.is_admin() then
    return new;
  end if;

  if (to_jsonb(new) - v_writable) is distinct from (to_jsonb(old) - v_writable) then
    raise exception 'Modification interdite : champ du match reserve a l''organisateur'
      using errcode = '42501';
  end if;

  -- Un match terminé ou en litige ne bouge plus côté joueur.
  if old.status::text in ('completed', 'forfeited', 'cancelled', 'disputed') then
    if (to_jsonb(new) - 'updated_at') is distinct from (to_jsonb(old) - 'updated_at') then
      raise exception 'Modification interdite : match termine ou en litige'
        using errcode = '42501';
    end if;
    return new;
  end if;

  -- Seule transition permise : vers in_progress, deux joueurs présents, à partir
  -- de 10 min avant l'heure (la salle ouvre à T-5 ; marge d'horloge).
  if new.status is distinct from old.status then
    if new.status::text <> 'in_progress'
       or old.status::text not in ('pending', 'scheduled', 'ready')
       or old.player1_id is null
       or old.player2_id is null
       or old.scheduled_at > now() + interval '10 minutes'
    then
      raise exception 'Modification interdite : changement de statut non autorise'
        using errcode = '42501';
    end if;
    new.started_at := now();
  elsif new.started_at is distinct from old.started_at then
    -- Réécriture (retry client) : l'heure de départ du serveur fait foi.
    new.started_at := old.started_at;
  end if;

  if new.room_code is distinct from old.room_code
     and v_uid is distinct from old.home_player_id
  then
    raise exception 'Modification interdite : le code est envoye par le joueur a domicile'
      using errcode = '42501';
  end if;

  if (new.player1_team_name is distinct from old.player1_team_name
      and v_uid is distinct from old.player1_id)
     or (new.player2_team_name is distinct from old.player2_team_name
         and v_uid is distinct from old.player2_id)
  then
    raise exception 'Modification interdite : nom d''equipe de l''adversaire'
      using errcode = '42501';
  end if;

  -- Présence : on ne confirme que la sienne, et on ne la retire pas.
  if (new.player1_ready is distinct from old.player1_ready
      and (v_uid is distinct from old.player1_id or not new.player1_ready))
     or (new.player2_ready is distinct from old.player2_ready
         and (v_uid is distinct from old.player2_id or not new.player2_ready))
  then
    raise exception 'Modification interdite : confirmation de presence'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function public.guard_matches_player_whitelist()
  from public, anon, authenticated;

-- Après trg_matches_guard_protected (ordre alphabétique) : ses messages, plus
-- précis, restent prioritaires. Avant trg_matches_home_player : la valeur que
-- ce dernier pose n'est donc pas prise pour une écriture du joueur.
drop trigger if exists trg_matches_guard_protected_whitelist on public.matches;
create trigger trg_matches_guard_protected_whitelist
  before update on public.matches
  for each row execute function public.guard_matches_player_whitelist();

-- ─── 2. Dames : jeu et état du match ────────────────────────────────
create or replace function public.guard_draughts_game_insert()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not exists (
    select 1
      from public.matches m
      join public.competitions c on c.id = m.competition_id
     where m.id = new.match_id
       and c.game = 'draughts'
       and m.status::text = 'in_progress'
  ) then
    raise exception 'Partie de dames impossible pour ce match'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_draughts_game_insert()
  from public, anon, authenticated;

drop trigger if exists trg_draughts_games_guard_insert on public.draughts_games;
create trigger trg_draughts_games_guard_insert
  before insert on public.draughts_games
  for each row execute function public.guard_draughts_game_insert();

-- Un résultat acquis n'est pas réécrit par une Edge Function (service_role).
-- L'arbitrage (resolve_dispute, replay_match, verdict admin) n'est pas concerné.
create or replace function public.guard_matches_service_result()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user = 'service_role'
     and old.status::text in ('completed', 'forfeited', 'cancelled', 'disputed')
     and (new.status is distinct from old.status
          or new.winner_id is distinct from old.winner_id
          or new.score1 is distinct from old.score1
          or new.score2 is distinct from old.score2)
  then
    raise exception 'Resultat deja acquis ou en litige'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_matches_service_result()
  from public, anon, authenticated, service_role;

drop trigger if exists trg_matches_guard_service_result on public.matches;
create trigger trg_matches_guard_service_result
  before update on public.matches
  for each row execute function public.guard_matches_service_result();

-- Fin de match par une autre voie → plus de partie active à réclamer.
create or replace function public.close_draughts_games_on_match_end()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.draughts_games
     set status = 'aborted', updated_at = now()
   where match_id = new.id and status = 'active';
  return new;
end;
$$;

revoke all on function public.close_draughts_games_on_match_end()
  from public, anon, authenticated;

drop trigger if exists trg_matches_close_draughts on public.matches;
create trigger trg_matches_close_draughts
  after update of status on public.matches
  for each row
  when (new.status in ('completed', 'forfeited', 'cancelled')
        and old.status is distinct from new.status)
  execute function public.close_draughts_games_on_match_end();

-- ─── 3. profiles ────────────────────────────────────────────────────
-- Rôles privilégiés : super-admin ou service_role (register-admin) uniquement.
drop policy if exists profiles_insert on public.profiles;
create policy profiles_insert on public.profiles
  for insert to public
  with check (
    (select public.is_super_admin())
    or ((select auth.uid()) = id
        and role = 'player'::public.user_role
        and is_active = true
        and deleted_at is null)
  );

drop policy if exists profiles_delete_admin on public.profiles;
create policy profiles_delete_admin on public.profiles
  for delete to public
  using ((select public.is_super_admin()));

create or replace function public.guard_profiles_insert_protected()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon') and not public.is_super_admin() then
    if new.role::text <> 'player'
       or new.admin_allowed_countries is not null
       or new.admin_allowed_sections is not null
    then
      raise exception 'Creation interdite : role et scope admin reserves au super-admin'
        using errcode = '42501';
    end if;
    -- Champs d'autorité : valeurs neutres, quoi qu'envoie le client.
    new.permanent_ban   := false;
    new.kyc_status      := 'none';
    new.kyc_verified_at := null;
    new.totp_secret     := null;
    new.totp_enabled    := false;
    new.backup_codes    := '[]'::jsonb;
    new.last_totp_step  := null;
    new.anonymized_at   := null;
    new.stats           :=
      '{"wins": 0, "losses": 0, "goals_scored": 0, "goals_conceded": 0}'::jsonb;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_profiles_insert_protected()
  from public, anon, authenticated;

drop trigger if exists trg_guard_profiles_insert_protected on public.profiles;
create trigger trg_guard_profiles_insert_protected
  before insert on public.profiles
  for each row execute function public.guard_profiles_insert_protected();

-- Modification : l'identifiant est figé, et un compte privilégié n'est
-- modifiable que par son titulaire ou un super-admin.
create or replace function public.guard_profiles_privileged_rows()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon') then
    if new.id is distinct from old.id then
      raise exception 'Modification interdite : identifiant de profil'
        using errcode = '42501';
    end if;
    if old.role::text <> 'player'
       and old.id is distinct from (select auth.uid())
       and not public.is_super_admin()
    then
      raise exception 'Modification interdite : compte reserve au super-admin'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_profiles_privileged_rows()
  from public, anon, authenticated;

drop trigger if exists trg_profiles_guard_privileged_rows on public.profiles;
create trigger trg_profiles_guard_privileged_rows
  before update on public.profiles
  for each row execute function public.guard_profiles_privileged_rows();
