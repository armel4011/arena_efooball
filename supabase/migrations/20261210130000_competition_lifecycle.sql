-- ════════════════════════════════════════════════════════════════════
-- Cycle de vie des compétitions (audit compétitions du 2026-12-09)
-- ════════════════════════════════════════════════════════════════════
--   1. P0 « poules puis élimination » : les qualifiés des poules n'étaient
--      jamais placés dans le tableau final (l'étape `advanceQualifiers`
--      n'existait pas) → `advance_group_qualifiers` + déclenchement
--      automatique à la fin du dernier match de poule.
--   2. P1 finale sans vainqueur (annulée) : la compétition restait ouverte
--      sans que personne ne soit prévenu → alerte admin + `last_bracket_error`.
--   3. P1 « Démarrer maintenant » ne générait rien pour championnat et
--      poules → génère le tableau pour tous les formats.
--   4. P1 tableau généré à la main par l'admin : matchs sans heure et
--      compétition jamais « en cours » → `activate_competition_bracket`,
--      appelé par l'app admin après la génération.
--   5. P2 match dames/échecs reprogrammé ou rejoué alors qu'une partie était
--      en cours : l'ancienne partie continuait avec ses horloges écoulées
--      (et le rejeu n'arrêtait pas la partie d'échecs) → la partie active est
--      abandonnée, une nouvelle démarrera.
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Passage des qualifiés des poules au tableau final ───────────
-- Ordre des têtes de série : 1ers de chaque poule (A, B, C…), puis 2es, etc.
-- Le tableau de 2^k places est complété par des exemptions. Le 1er tour
-- oppose la tête de série i à la tête de série (taille-1-i) : un 1er de
-- poule affronte un qualifié moins bien classé d'une autre poule.
create or replace function public.advance_group_qualifiers(p_competition_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_comp        record;
  v_groups_ph   uuid;
  v_ko_ph       uuid;
  v_q           int;
  v_seeds       uuid[] := array[]::uuid[];
  v_r1          uuid[];
  v_size        int;
  v_pairs       int;
  v_i           int;
  v_pos         int;
  v_g           record;
  v_qualified   int;
  v_interval    int;
  v_mid         uuid;
begin
  select * into v_comp from public.competitions where id = p_competition_id for update;
  if not found or v_comp.status::text <> 'ongoing'
     or v_comp.format::text <> 'groups_then_knockout' then
    return 0;
  end if;

  select id into v_groups_ph from public.phases
   where competition_id = p_competition_id and type = 'groups'
   order by phase_order limit 1;
  select id into v_ko_ph from public.phases
   where competition_id = p_competition_id and type = 'knockout'
   order by phase_order limit 1;
  if v_groups_ph is null or v_ko_ph is null then
    return 0;
  end if;

  -- Poules pas terminées : rien à faire.
  if exists (select 1 from public.matches
              where competition_id = p_competition_id and phase_id = v_groups_ph
                and status::text not in ('completed', 'forfeited', 'cancelled')) then
    return 0;
  end if;

  -- 1er tour du tableau final, dans l'ordre du tableau.
  select array_agg(m.id order by coalesce(bn.position_in_round, m.match_number), m.match_number)
    into v_r1
    from public.matches m
    left join public.bracket_nodes bn on bn.match_id = m.id
   where m.competition_id = p_competition_id and m.phase_id = v_ko_ph
     and m.round = (select min(round) from public.matches
                     where competition_id = p_competition_id and phase_id = v_ko_ph);
  if v_r1 is null then
    return 0;
  end if;

  -- Déjà fait (au moins un joueur placé) : idempotent.
  if exists (select 1 from public.matches
              where id = any(v_r1)
                and (player1_id is not null or player2_id is not null
                     or status::text <> 'pending')) then
    return 0;
  end if;

  v_q := greatest(coalesce((v_comp.format_config->>'qualifiers_per_group')::int, 2), 1);

  -- Classements à jour.
  for v_g in select id from public.groups where phase_id = v_groups_ph order by group_number loop
    perform public.recalculate_group_standings(v_g.id);
  end loop;

  for v_i in 1..v_q loop
    select v_seeds || coalesce(array_agg(gm.profile_id order by g.group_number), array[]::uuid[])
      into v_seeds
      from public.groups g
      join public.group_memberships gm on gm.group_id = g.id and gm.position = v_i
     where g.phase_id = v_groups_ph;
  end loop;

  v_qualified := coalesce(array_length(v_seeds, 1), 0);
  v_pairs := array_length(v_r1, 1);
  v_size := v_pairs * 2;
  if v_qualified = 0 then
    return 0;
  end if;
  -- Complète avec des exemptions (NULL) jusqu'à la taille du tableau.
  while coalesce(array_length(v_seeds, 1), 0) < v_size loop
    v_seeds := v_seeds || null::uuid;
  end loop;

  -- Paire i (tête de série i contre taille-1-i). Les meilleures têtes de série
  -- sont réparties dans les deux moitiés du tableau.
  for v_i in 0..(v_pairs - 1) loop
    v_pos := case when v_i % 2 = 0 then v_i / 2 else v_pairs - 1 - v_i / 2 end;
    update public.matches
       set player1_id = v_seeds[v_i + 1],
           player2_id = v_seeds[v_size - v_i],
           home_player_id = v_seeds[v_i + 1],
           updated_at = now()
     where id = v_r1[v_pos + 1];
  end loop;

  update public.phases set status = 'completed' where id = v_groups_ph;
  update public.phases set status = 'in_progress', started_at = coalesce(started_at, now())
   where id = v_ko_ph;

  -- Programme le 1er tour (exemption → victoire directe, case vide → annulé).
  v_interval := coalesce(v_comp.match_interval_minutes, 0);
  foreach v_mid in array v_r1 loop
    perform public._schedule_knockout_match_if_ready(v_mid, v_interval);
  end loop;

  return v_qualified;
end;
$$;

revoke all on function public.advance_group_qualifiers(uuid) from public, anon, authenticated;

create or replace function public._advance_groups_on_match_end()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  if new.group_id is not null
     and new.status::text in ('completed', 'forfeited', 'cancelled')
     and old.status::text not in ('completed', 'forfeited', 'cancelled') then
    begin
      perform public.advance_group_qualifiers(new.competition_id);
    exception when others then
      raise warning 'advance_group_qualifiers % : %', new.competition_id, sqlerrm;
      update public.competitions
         set last_bracket_error = 'Passage des qualifiés impossible : ' || sqlerrm
       where id = new.competition_id;
    end;
  end if;
  return null;
end;
$$;

revoke all on function public._advance_groups_on_match_end() from public, anon, authenticated;

drop trigger if exists z_advance_group_qualifiers on public.matches;
create trigger z_advance_group_qualifiers
  after update of status on public.matches
  for each row execute function public._advance_groups_on_match_end();

-- Garde d'accès pour l'appel manuel par un admin.
create or replace function public.admin_advance_group_qualifiers(p_competition_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_country text;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select country_code into v_country from public.competitions where id = p_competition_id;
  if not public.admin_can_country(auth.uid(), v_country) then
    raise exception 'Compte non autorise sur ce pays' using errcode = '42501';
  end if;
  return public.advance_group_qualifiers(p_competition_id);
end;
$$;

revoke all on function public.admin_advance_group_qualifiers(uuid) from public, anon;
grant execute on function public.admin_advance_group_qualifiers(uuid) to authenticated;

-- ─── 2. Finale sans vainqueur : alerte admin ─────────────────────────
create or replace function public._alert_final_without_winner()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_comp record;
  v_msg  text := 'Finale terminée sans vainqueur : donner un verdict ou rejouer la finale pour clôturer la compétition.';
begin
  if new.status::text not in ('completed', 'forfeited', 'cancelled')
     or old.status::text in ('completed', 'forfeited', 'cancelled')
     or new.winner_id is not null then
    return null;
  end if;

  begin
    if not exists (
      select 1 from public.bracket_nodes bn
       where bn.match_id = new.id
         and not bn.is_third_place_match
         and bn.round_number = (select max(b2.round_number) from public.bracket_nodes b2
                                 where b2.competition_id = bn.competition_id
                                   and not b2.is_third_place_match)) then
      return null;
    end if;

    select id, name, country_code, last_bracket_error into v_comp
      from public.competitions where id = new.competition_id;
    if v_comp.last_bracket_error is not distinct from v_msg then
      return null;
    end if;

    update public.competitions set last_bracket_error = v_msg where id = v_comp.id;

    insert into public.notifications (user_id, type, title, body, data)
    select p.id, 'competition_attention',
           'Compétition à débloquer',
           'La finale de « ' || v_comp.name || ' » s''est terminée sans vainqueur. '
             || 'Donne un verdict ou fais rejouer la finale pour clôturer la compétition.',
           jsonb_build_object('competition_id', v_comp.id, 'match_id', new.id)
      from public.profiles p
     where p.role = 'super_admin'
        or (p.role = 'admin' and public.admin_can_country(p.id, v_comp.country_code));
  exception when others then
    raise warning '_alert_final_without_winner % : %', new.id, sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function public._alert_final_without_winner() from public, anon, authenticated;

drop trigger if exists z_alert_final_without_winner on public.matches;
create trigger z_alert_final_without_winner
  after update of status on public.matches
  for each row execute function public._alert_final_without_winner();

-- La compétition se clôture ensuite (verdict, rejeu) : on efface l'alerte.
create or replace function public._clear_final_alert_on_close()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  if new.status::text = 'completed' and old.status::text <> 'completed'
     and new.last_bracket_error like 'Finale terminée sans vainqueur%' then
    new.last_bracket_error := null;
  end if;
  return new;
end;
$$;

revoke all on function public._clear_final_alert_on_close() from public, anon, authenticated;

drop trigger if exists trg_competitions_clear_final_alert on public.competitions;
create trigger trg_competitions_clear_final_alert
  before update of status on public.competitions
  for each row execute function public._clear_final_alert_on_close();

-- ─── 3. « Démarrer maintenant » pour tous les formats ────────────────
create or replace function public.start_competition_now(p_competition_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_comp      record;
  v_confirmed integer;
  v_count     integer;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select id, name, format::text as format, country_code
    into v_comp
    from public.competitions
   where id = p_competition_id;
  if v_comp.id is null then
    raise exception 'Compétition introuvable';
  end if;

  if not public.admin_can_country(auth.uid(), v_comp.country_code) then
    raise exception 'Compte non autorise sur ce pays' using errcode = '42501';
  end if;

  select count(*) into v_confirmed
    from public.competition_registrations
   where competition_id = p_competition_id and status = 'confirmed';
  if v_confirmed < 2 then
    raise exception 'Au moins 2 joueurs confirmés sont requis pour démarrer';
  end if;

  insert into public.notifications (user_id, type, title, body, data)
  select distinct r.player_id, 'competition_starting',
    '🚀 Le tournoi démarre !',
    'La compétition « ' || v_comp.name || ' » démarre avec ' || v_confirmed
      || ' joueur(s). Prépare-toi, ton premier match arrive !',
    jsonb_build_object('competition_id', p_competition_id,
                       'route', '/competitions/' || p_competition_id)
  from public.competition_registrations r
  where r.competition_id = p_competition_id and r.status = 'confirmed';
  get diagnostics v_count = row_count;

  if v_comp.format = 'single_elimination' then
    perform public.generate_single_elim_bracket(p_competition_id);
  elsif v_comp.format = 'round_robin' then
    perform public.generate_round_robin_bracket(p_competition_id);
  elsif v_comp.format = 'groups_then_knockout' then
    perform public.generate_groups_then_knockout_bracket(p_competition_id);
  else
    update public.competitions
       set status = 'registration_closed'
     where id = p_competition_id;
  end if;

  return v_count;
end;
$$;

-- ─── 4. Activation d'un tableau généré à la main ─────────────────────
-- Programme le 1er tour (matchs `pending` à deux joueurs de la première
-- phase) et passe la compétition « en cours ». Sans cela : pas d'heure de
-- match, pas de forfait automatique, pas de clôture.
create or replace function public.activate_competition_bracket(p_competition_id uuid)
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_comp   record;
  v_first  uuid;
  v_at     timestamptz;
  v_count  integer;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select * into v_comp from public.competitions where id = p_competition_id for update;
  if not found then
    raise exception 'Compétition introuvable';
  end if;
  if not public.admin_can_country(auth.uid(), v_comp.country_code) then
    raise exception 'Compte non autorise sur ce pays' using errcode = '42501';
  end if;

  select id into v_first from public.phases
   where competition_id = p_competition_id order by phase_order limit 1;

  v_at := greatest(coalesce(v_comp.start_date, now()), now() + interval '5 minutes');

  update public.matches
     set status = 'scheduled'::match_status,
         scheduled_at = coalesce(scheduled_at, v_at),
         updated_at = now()
   where competition_id = p_competition_id
     and status::text = 'pending'
     and round = 1
     and player1_id is not null and player2_id is not null
     and (v_first is null or phase_id is null or phase_id = v_first);
  get diagnostics v_count = row_count;

  if v_comp.status::text in ('draft', 'registration_open', 'registration_closed') then
    update public.competitions
       set status = 'ongoing'::competition_status, updated_at = now()
     where id = p_competition_id;
  end if;

  return v_count;
end;
$$;

revoke all on function public.activate_competition_bracket(uuid) from public, anon;
grant execute on function public.activate_competition_bracket(uuid) to authenticated;

-- ─── 5. Reprogrammation / rejeu : abandon de la partie in-app active ─
create or replace function public._abort_inapp_games_on_reset()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  if (old.status::text = 'in_progress' and new.status::text in ('scheduled', 'pending', 'ready'))
     or (new.replayed_at is distinct from old.replayed_at) then
    update public.draughts_games set status = 'aborted'
     where match_id = new.id and status = 'active';
    update public.chess_games set status = 'aborted'
     where match_id = new.id and status = 'active';
  end if;
  return null;
end;
$$;

revoke all on function public._abort_inapp_games_on_reset() from public, anon, authenticated;

drop trigger if exists trg_matches_abort_inapp_games on public.matches;
create trigger trg_matches_abort_inapp_games
  after update of status, replayed_at on public.matches
  for each row execute function public._abort_inapp_games_on_reset();

-- ─── 6. Génération manuelle (admin) via les générateurs serveur ──────
-- Championnat et poules : les générateurs SQL créent le classement (groupe),
-- programment le 1er tour et passent la compétition « en cours ». Les
-- générateurs de l'app ne le faisaient pas (pas de classement en
-- championnat → mort subite sans fin aux dames/échecs ; exemptions de
-- poules écrites avec un identifiant invalide).
create or replace function public.admin_generate_bracket(
  p_competition_id uuid,
  p_group_count    integer default null,
  p_qualifiers     integer default null
)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_comp record;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select id, format::text as format, country_code into v_comp
    from public.competitions where id = p_competition_id;
  if v_comp.id is null then
    raise exception 'Compétition introuvable';
  end if;
  if not public.admin_can_country(auth.uid(), v_comp.country_code) then
    raise exception 'Compte non autorise sur ce pays' using errcode = '42501';
  end if;
  if exists (select 1 from public.matches where competition_id = p_competition_id) then
    raise exception 'Le tableau existe déjà';
  end if;

  if v_comp.format = 'round_robin' then
    perform public.generate_round_robin_bracket(p_competition_id);
  elsif v_comp.format = 'groups_then_knockout' then
    if p_group_count is not null or p_qualifiers is not null then
      update public.competitions
         set format_config = coalesce(format_config, '{}'::jsonb)
               || jsonb_strip_nulls(jsonb_build_object(
                    'group_count', p_group_count,
                    'qualifiers_per_group', p_qualifiers))
       where id = p_competition_id;
    end if;
    perform public.generate_groups_then_knockout_bracket(p_competition_id);
  elsif v_comp.format = 'single_elimination' then
    perform public.generate_single_elim_bracket(p_competition_id);
  else
    raise exception 'Format non pris en charge : %', v_comp.format;
  end if;
end;
$$;

revoke all on function public.admin_generate_bracket(uuid, integer, integer) from public, anon;
grant execute on function public.admin_generate_bracket(uuid, integer, integer) to authenticated;
