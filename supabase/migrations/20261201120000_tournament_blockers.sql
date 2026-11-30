-- Blocages de tournoi (audit écrans 2026-11-30).
--
--   1. `home_player_id` n'était posé qu'à la génération du 1er tour : dès le 2e
--      tour (et pour tout bracket généré par l'admin) aucun joueur n'était
--      « domicile », la salle de match restait bloquée pour les deux.
--   2. Un nul sans vainqueur était accepté en élimination directe : match
--      `completed` sans `winner_id`, la cascade n'avançait plus.
--   3. Les rappels pointaient vers `/matches/<id>` alors que l'app joueur
--      expose `/match/<id>`.

-- ─── 1. Domicile par défaut dès que les deux joueurs sont connus ────
create or replace function public.set_default_home_player()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.player1_id is not null
     and new.player2_id is not null
     and (new.home_player_id is null
          or (new.home_player_id is distinct from new.player1_id
              and new.home_player_id is distinct from new.player2_id))
  then
    new.home_player_id := new.player1_id;
  end if;
  return new;
end;
$$;

revoke all on function public.set_default_home_player() from public, anon, authenticated;

drop trigger if exists trg_matches_home_player on public.matches;
create trigger trg_matches_home_player
  before insert or update of player1_id, player2_id, home_player_id
  on public.matches
  for each row execute function public.set_default_home_player();

-- Rattrapage des matchs non terminés déjà bloqués.
update public.matches
   set home_player_id = player1_id
 where home_player_id is null
   and player1_id is not null
   and player2_id is not null
   and status::text not in ('completed', 'forfeited', 'cancelled');

-- ─── 2. Pas de nul sans vainqueur en élimination directe ────────────
-- Élimination directe = hors poule ET (nœud de bracket OU phase knockout). Un
-- round-robin généré par l'admin n'a pas de group_id : le nul y reste permis.
create or replace function public._is_knockout_match(
  p_match_id uuid, p_group_id uuid, p_phase_id uuid
) returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p_group_id is null
     and (exists (select 1 from public.bracket_nodes bn
                   where bn.match_id = p_match_id)
          or exists (select 1 from public.phases p
                      where p.id = p_phase_id and p.type::text = 'knockout'));
$$;

revoke all on function public._is_knockout_match(uuid, uuid, uuid)
  from public, anon, authenticated;

create or replace function public.guard_knockout_result()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.status::text = 'completed'
     and new.winner_id is null
     and new.player1_id is not null
     and new.player2_id is not null
     and public._is_knockout_match(new.id, new.group_id, new.phase_id)
  then
    raise exception 'Un match à élimination directe doit avoir un vainqueur (tirs au but en cas d''égalité)'
      using errcode = 'AR001';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_knockout_result() from public, anon, authenticated;

drop trigger if exists trg_matches_knockout_result on public.matches;
create trigger trg_matches_knockout_result
  before insert or update of status, winner_id on public.matches
  for each row execute function public.guard_knockout_result();

-- Refus dès la SOUMISSION : sans cela deux joueurs d'accord sur un nul
-- n'apprendraient le refus qu'à la finalisation, sans moyen de corriger.
create or replace function public.guard_knockout_score_submission()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.matches;
  v_pens  boolean;
begin
  select * into v_match from public.matches where id = new.match_id;
  if not found
     or not public._is_knockout_match(v_match.id, v_match.group_id, v_match.phase_id)
  then
    return new;
  end if;

  -- Même règle que finalize_match_score : les tirs au but, s'ils sont tous deux
  -- renseignés, priment sur le score.
  v_pens := coalesce((new.payload ->> 'via_penalties')::boolean, false)
    and (new.payload ->> 'penalty1') is not null
    and (new.payload ->> 'penalty2') is not null;

  if (v_pens
      and (new.payload ->> 'penalty1')::int = (new.payload ->> 'penalty2')::int)
     or (not v_pens
         and (new.payload ->> 'score1')::int = (new.payload ->> 'score2')::int)
  then
    raise exception 'Match à élimination directe : en cas d''égalité, renseigne les tirs au but'
      using errcode = 'AR001';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_knockout_score_submission()
  from public, anon, authenticated;

drop trigger if exists trg_match_events_knockout_score on public.match_events;
create trigger trg_match_events_knockout_score
  before insert on public.match_events
  for each row
  when (new.type = 'score_submitted')
  execute function public.guard_knockout_score_submission();

-- ─── 3. Route des rappels ───────────────────────────────────────────
-- Réécriture EN PLACE (corps inchangé par ailleurs) pour ne pas risquer de
-- perdre une garde en recopiant ces deux longues fonctions.
do $do$
declare
  v_sig regprocedure;
begin
  foreach v_sig in array array[
    'public._dispatch_match_reminders()'::regprocedure,
    'public.notify_match_room_activated()'::regprocedure
  ] loop
    execute replace(pg_get_functiondef(v_sig), '''/matches/''', '''/match/''');
    if pg_get_functiondef(v_sig) like '%/matches/%' then
      raise exception 'Route de rappel non corrigée dans %', v_sig;
    end if;
  end loop;
end;
$do$;

-- Notifications déjà stockées (boîte de réception).
update public.notifications
   set data = jsonb_set(
     data, '{route}',
     to_jsonb(regexp_replace(data ->> 'route', '^/matches/', '/match/')))
 where data ->> 'route' like '/matches/%';
