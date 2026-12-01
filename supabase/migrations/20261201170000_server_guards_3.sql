-- Gardes serveur, suite : droits, argent, déroulement des tournois.
--
-- Les corps de fonctions existants sont modifiés sur place (ancre vérifiée) :
-- une ancre absente fait échouer la migration au lieu d'écraser une version.

create function pg_temp._patch(p_fn regprocedure, p_anchor text, p_new text)
returns void language plpgsql as $$
declare
  v_def text := replace(pg_get_functiondef(p_fn), E'\r', '');
begin
  if position(p_anchor in v_def) = 0 then
    raise exception '% : ancre introuvable (%)', p_fn, left(p_anchor, 60);
  end if;
  execute replace(v_def, p_anchor, p_new);
end;
$$;

-- ═══ 1. DROITS ══════════════════════════════════════════════════════

-- a) Un visiteur sans compte n'écrit nulle part ; personne ne vide une table.
revoke insert, update, delete, truncate on all tables in schema public from anon;
revoke truncate on all tables in schema public from authenticated;
alter default privileges in schema public
  revoke insert, update, delete, truncate on tables from anon;
alter default privileges in schema public
  revoke truncate on tables from authenticated;

-- b) Double authentification : écrite par les Edge Functions uniquement.
create function public.guard_profiles_totp()
returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if current_user in ('authenticated', 'anon')
     and (new.totp_secret is distinct from old.totp_secret
          or new.totp_enabled is distinct from old.totp_enabled
          or new.backup_codes is distinct from old.backup_codes
          or new.last_totp_step is distinct from old.last_totp_step)
  then
    raise exception 'Modification interdite : double authentification reservee au service'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_profiles_totp() from public, anon, authenticated;
create trigger trg_profiles_guard_totp before update on public.profiles
  for each row execute function public.guard_profiles_totp();

-- c) Réglages globaux et preuves : super-admin.
alter policy app_config_insert_admin on public.app_config
  with check ((select public.is_super_admin()));
alter policy app_config_update_admin on public.app_config
  using ((select public.is_super_admin())) with check ((select public.is_super_admin()));
alter policy app_config_delete_admin on public.app_config
  using ((select public.is_super_admin()));
alter policy streams_delete_admin on public.streams
  using ((select public.is_super_admin()));
alter policy disputes_delete_admin on public.disputes
  using ((select public.is_super_admin()));
alter policy match_events_update_admin on public.match_events
  using ((select public.is_super_admin())) with check ((select public.is_super_admin()));
alter policy match_events_delete_admin on public.match_events
  using ((select public.is_super_admin()));
-- Un événement est toujours signé de son auteur, admin compris.
alter policy match_events_insert on public.match_events
  with check ((select auth.uid()) = created_by
    and ((select public.is_admin())
         or exists (select 1 from public.matches m
                     where m.id = match_events.match_id
                       and (select auth.uid()) in (m.player1_id, m.player2_id))));
alter policy competitions_insert_admin on public.competitions
  with check ((select public.is_admin())
    and public.admin_can_country((select auth.uid()), country_code));

-- d) Match à cagnotte : un admin simple ne touche ni aux présences, ni au code,
--    ni à l'hôte, et ne reprogramme que vers l'avenir.
select pg_temp._patch('public.guard_matches_prize_admin()',
$a$             or new.status::text not in ('pending', 'scheduled')))$a$,
$b$             or new.player1_ready or new.player2_ready
             or new.status::text not in ('pending', 'scheduled')))$b$);
select pg_temp._patch('public.guard_matches_prize_admin()',
$a$                or new.competition_id is distinct from old.competition_id))$a$,
$b$                or new.competition_id is distinct from old.competition_id
                or new.player1_ready is distinct from old.player1_ready
                or new.player2_ready is distinct from old.player2_ready
                or new.home_player_id is distinct from old.home_player_id
                or new.room_code is distinct from old.room_code
                or new.replayed_at is distinct from old.replayed_at
                or (new.scheduled_at is distinct from old.scheduled_at
                    and new.scheduled_at < now())))$b$);
-- Un admin simple peut être lui-même joueur : ses propres présences et son code
-- restent régis par la liste blanche des joueurs, donc refusés ici à dessein.

-- e) Tableau figé dès le premier match joué d'une compétition à cagnotte.
create function public.guard_bracket_nodes_prize()
returns trigger language plpgsql set search_path = public, pg_temp as $$
declare
  v_comp uuid := case when tg_op = 'DELETE' then old.competition_id
                      else new.competition_id end;
begin
  if current_user in ('authenticated', 'anon')
     and not public.is_super_admin()
     and public.competition_has_prize(v_comp)
     and exists (select 1 from public.matches m
                  where m.competition_id = v_comp
                    and m.status::text in ('in_progress', 'completed', 'disputed'))
  then
    raise exception 'Modification interdite : tableau d''une competition a cagnotte en cours'
      using errcode = '42501';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;
revoke all on function public.guard_bracket_nodes_prize() from public, anon, authenticated;
create trigger trg_bracket_nodes_guard_prize
  before insert or update or delete on public.bracket_nodes
  for each row execute function public.guard_bracket_nodes_prize();

-- f) Classement et clôture d'une compétition à cagnotte ; devise des gains.
select pg_temp._patch('public.guard_registrations_final_rank()',
$a$     and exists (
       select 1 from public.competitions c
       where c.id = new.competition_id
         and c.status = 'completed'
     )
$a$, '');
select pg_temp._patch('public.guard_competitions_financial_columns()',
$a$       or new.registration_fee is distinct from old.registration_fee
$a$,
$b$       or new.registration_fee is distinct from old.registration_fee
       or new.registration_currency is distinct from old.registration_currency
       or (new.status is distinct from old.status
           and new.status::text = 'completed'
           and public.competition_has_prize(old.id))
$b$);

-- ═══ 2. ARGENT ══════════════════════════════════════════════════════

-- a) Les frais se lisent même si la compétition vient de se remplir : le joueur
--    a déjà envoyé l'argent, son paiement doit laisser une trace.
create function public._competition_fee(p_competition_id uuid)
returns table (fee numeric, currency text)
language sql stable security definer set search_path = public, pg_temp as $$
  select registration_fee, registration_currency
    from public.competitions where id = p_competition_id;
$$;
revoke all on function public._competition_fee(uuid) from public, anon;
grant execute on function public._competition_fee(uuid) to authenticated, service_role;
select pg_temp._patch('public.guard_payments_amount()',
$a$    select registration_fee, registration_currency
      into v_fee, v_currency
      from public.competitions
      where id = new.competition_id;$a$,
$b$    select f.fee, f.currency into v_fee, v_currency
      from public._competition_fee(new.competition_id) f;$b$);

-- b) Validation tardive ou sans place : argent à rembourser, jamais une
--    inscription sans match.
create or replace function public.on_payment_validated()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_status text;
  v_max    integer;
  v_name   text;
begin
  if new.status = 'succeeded' and old.status is distinct from 'succeeded' then
    select status::text, max_players, name into v_status, v_max, v_name
      from public.competitions where id = new.competition_id for update;

    if v_status in ('registration_open', 'registration_closed', 'to_reprogram')
       and not exists (select 1 from public.matches m
                        where m.competition_id = new.competition_id)
       and (select count(*) from public.competition_registrations r
             where r.competition_id = new.competition_id
               and r.status = 'confirmed'
               and r.player_id <> new.user_id) < v_max
    then
      insert into public.competition_registrations
        (competition_id, player_id, status, payment_id)
      values (new.competition_id, new.user_id, 'confirmed', new.id)
      on conflict (competition_id, player_id) do update
        set status = 'confirmed', payment_id = excluded.payment_id;
    else
      update public.payments set status = 'refund_pending' where id = new.id;
      insert into public.notifications (user_id, type, title, body, data)
      values (new.user_id, 'payment_refund_pending', 'Remboursement en cours',
        'Ton paiement pour « ' || coalesce(v_name, 'la compétition')
          || ' » a bien été reçu, mais il n''y a plus de place. Il te sera remboursé.',
        jsonb_build_object('payment_id', new.id, 'route', '/payments/history'));
    end if;
  end if;
  return new;
end;
$$;

-- c) Annulation : un paiement non encore vérifié reste à vérifier (le valider le
--    place alors en remboursement) au lieu d'être rejeté en bloc.
select pg_temp._patch('public.cancel_competition(uuid)',
$a$  update public.payments
     set status = 'rejected',
         rejection_reason = 'Competition annulee'
   where competition_id = p_competition_id
     and status = 'awaiting_admin';

$a$, '');
select pg_temp._patch('public.delete_competition_cascade(uuid)',
$a$     and status = 'refund_pending';$a$,
$b$     and status in ('refund_pending', 'awaiting_admin');$b$);
select pg_temp._patch('public.delete_competition_cascade(uuid)',
'% remboursement(s) en attente (refund_pending) a traiter',
'% paiement(s) a verifier ou a rembourser (refund_pending) a traiter');

-- d) Gains.
select pg_temp._patch('public.claim_payout(uuid,text,text)',
$a$v_status <> 'pending_admin_validation'$a$,
$b$v_status not in ('pending_admin_validation', 'validated')$b$);
select pg_temp._patch('public.mark_payout_paid(uuid)',
$a$  if coalesce(trim(v_phone), '') = '' then$a$,
$b$  if v_status in ('cancelled', 'refunded') then
    raise exception 'Versement annule ou rembourse' using errcode = '42501';
  end if;
  if coalesce(trim(v_phone), '') = '' then$b$);
select pg_temp._patch('public.generate_payouts(uuid)',
$a$  if v_dist is null or jsonb_typeof(v_dist) <> 'array' then$a$,
$b$  if exists (select 1 from public.disputes d
               join public.matches m on m.id = d.match_id
              where m.competition_id = p_competition_id
                and d.status in ('open', 'bot_review', 'admin_review')) then
    raise exception 'Un litige est encore ouvert sur cette competition'
      using errcode = '42501';
  end if;
  if v_dist is null or jsonb_typeof(v_dist) <> 'array' then$b$);

-- ═══ 3. TOURNOIS ════════════════════════════════════════════════════

-- a) Exemptions réparties : chaque match du 1er tour a au moins un joueur.
select pg_temp._patch('public.generate_single_elim_bracket(uuid)',
$a$v_round1_padded := v_players || array_fill(NULL::uuid, ARRAY[v_byes]);$a$,
$b$v_round1_padded := (
      SELECT array_agg(CASE WHEN s % 2 = 1 THEN v_players[(s + 1) / 2]
                            ELSE v_players[v_size / 2 + s / 2] END ORDER BY s)
        FROM generate_series(1, v_size) s);$b$);

-- b) Tour suivant : même phase ; un match annulé fait avancer ; un match dont
--    aucun joueur ne peut arriver est annulé à son tour.
do $do$
declare
  v_def text := pg_get_functiondef('public.try_schedule_next_round(uuid)'::regprocedure);
  v_new text;
begin
  v_new := regexp_replace(v_def, 'round( *)= (v_match\.round|v_next_round)',
    '\& AND phase_id IS NOT DISTINCT FROM v_match.phase_id', 'g');
  if v_new = v_def then raise exception 'try_schedule_next_round : ancre phase'; end if;
  v_def := v_new;
  v_new := replace(v_def, E'         );\nEND;', $b$         );

  UPDATE matches
     SET status      = 'cancelled'::match_status,
         finished_at = now(),
         updated_at  = now()
   WHERE competition_id = v_match.competition_id
     AND phase_id IS NOT DISTINCT FROM v_match.phase_id
     AND round        = v_next_round
     AND status::text = 'pending'
     AND player1_id IS NULL AND player2_id IS NULL
     AND public._is_knockout_match(id, group_id, phase_id);
END;$b$);
  if v_new = v_def then raise exception 'try_schedule_next_round : ancre fin'; end if;
  execute v_new;
end;
$do$;
select pg_temp._patch('public.trigger_try_schedule_next_round()',
$a$NEW.status::text IN ('completed', 'forfeited')$a$,
$b$NEW.status::text IN ('completed', 'forfeited', 'cancelled')$b$);
select pg_temp._patch('public.trigger_try_schedule_next_round()',
$a$OLD.status::text NOT IN ('completed', 'forfeited')$a$,
$b$OLD.status::text NOT IN ('completed', 'forfeited', 'cancelled')$b$);

-- c) Forfait et litige : deux joueurs connus ; pas de litige de score aux dames
--    (résultat arbitré par le serveur) ni avant l'heure du match.
select pg_temp._patch('public.forfeit_match(uuid,text)',
$a$  v_opponent := case when v_uid = v_p1$a$,
$b$  if v_p1 is null or v_p2 is null then
    raise exception 'Adversaire pas encore connu : forfait impossible'
      using errcode = '22023';
  end if;
  v_opponent := case when v_uid = v_p1$b$);
create or replace function public.flag_score_dispute(p_match_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid    uuid := auth.uid();
  v_p1     uuid;
  v_p2     uuid;
  v_status public.match_status;
begin
  select player1_id, player2_id, status into v_p1, v_p2, v_status
    from public.matches where id = p_match_id for update;
  if not found then raise exception 'Match introuvable' using errcode = 'P0002'; end if;
  if v_uid is null or (v_uid is distinct from v_p1 and v_uid is distinct from v_p2) then
    raise exception 'Seul un joueur du match peut ouvrir un litige' using errcode = '42501';
  end if;
  if v_status in ('completed', 'cancelled', 'forfeited') then
    raise exception 'Match deja finalise (statut %)', v_status using errcode = '42501';
  end if;
  if v_p1 is null or v_p2 is null
     or exists (select 1 from public.matches m
                 where m.id = p_match_id
                   and m.status::text <> 'in_progress'
                   and m.scheduled_at > now() + interval '10 minutes')
     or exists (select 1 from public.matches m
                  join public.competitions c on c.id = m.competition_id
                 where m.id = p_match_id and c.game = 'draughts')
  then
    raise exception 'Litige de score impossible sur ce match' using errcode = '22023';
  end if;
  update public.matches set status = 'disputed'
   where id = p_match_id and status is distinct from 'disputed';
  if not exists (
    select 1 from public.disputes d
    where d.match_id = p_match_id and d.status in ('open', 'bot_review', 'admin_review')
  ) then
    insert into public.disputes (match_id, opened_by, status, reason, escalation_level)
    values (p_match_id, v_uid, 'open', 'Désaccord sur le score', 0);
  end if;
end;
$$;

-- d) Horloge des dames : seule une partie réellement en cours se perd au temps.
do $do$
declare
  v_def text := replace(pg_get_functiondef('public.finalize_expired_draughts_timeouts()'::regprocedure), E'\r', '');
  v_old text;
begin
  v_old := v_def;
  v_def := replace(v_def, $a$AND m.status::text NOT IN ('completed', 'cancelled', 'forfeited')$a$,
$b$AND m.status::text = 'in_progress'
       AND EXISTS (SELECT 1 FROM competitions c
                    WHERE c.id = m.competition_id AND c.game = 'draughts')$b$);
  if v_def = v_old then raise exception 'draughts : ancre selection'; end if;
  v_old := v_def;
  v_def := replace(v_def, $a$AND status::text NOT IN ('completed', 'cancelled', 'forfeited');$a$, $b$AND status::text = 'in_progress';$b$);
  if v_def = v_old then raise exception 'draughts : ancre maj'; end if;
  v_old := v_def;
  v_def := replace(v_def, E'    IF r.current_turn = ''white'' THEN', E'    BEGIN\n    IF r.current_turn = ''white'' THEN');
  if v_def = v_old then raise exception 'draughts : ancre bloc'; end if;
  v_old := v_def;
  v_def := replace(v_def, '    v_count := v_count + 1;',
    E'    v_count := v_count + 1;\n    EXCEPTION WHEN OTHERS THEN\n      RAISE WARNING ''draughts timeout % : %'', r.match_id, SQLERRM;\n    END;');
  if v_def = v_old then raise exception 'draughts : ancre fin'; end if;
  execute v_def;
end;
$do$;

-- e) Absences : un match rejoué repart de zéro ; un match en erreur ne bloque
--    plus les autres ; délai plancher de 10 min.
do $do$
declare
  v_def text := replace(
    pg_get_functiondef('public.auto_forfeit_stale_matches()'::regprocedure), E'\r', '');
  v_old text;
begin
  v_old := v_def;
  v_def := replace(v_def, E'begin\n  for v_m in',
    E'begin\n  v_deadline_min := greatest(v_deadline_min, 10);\n  for v_m in');
  if v_def = v_old then raise exception 'auto_forfeit : ancre delai'; end if;
  v_old := v_def;
  v_def := replace(v_def, E'm.player1_ready, m.player2_ready\n',
    E'm.player1_ready, m.player2_ready,\n           coalesce(m.replayed_at, ''-infinity''::timestamptz) as since\n');
  if v_def = v_old then raise exception 'auto_forfeit : ancre since'; end if;
  v_old := v_def;
  v_def := replace(v_def, 's.match_id = v_m.id',
    's.match_id = v_m.id and coalesce(s.started_at, now()) > v_m.since');
  v_def := replace(v_def, 'e.match_id = v_m.id',
    'e.match_id = v_m.id and e.created_at > v_m.since');
  if v_def = v_old then raise exception 'auto_forfeit : ancre preuves'; end if;
  v_old := v_def;
  v_def := replace(v_def, E'    if v_action = ''forfeit'' then\n',
    E'    begin\n    if v_action = ''forfeit'' then\n');
  if v_def = v_old then raise exception 'auto_forfeit : ancre bloc'; end if;
  v_old := v_def;
  v_def := replace(v_def, E'  end loop;',
    E'    exception when others then\n      raise warning ''auto_forfeit % : %'', v_m.id, sqlerrm;\n    end;\n  end loop;');
  if v_def = v_old then raise exception 'auto_forfeit : ancre boucle'; end if;
  execute v_def;
end;
$do$;

-- f) Retirer du tableau ce qu'un résultat annulé avait fait avancer.
create function public._unpropagate_match(p_match_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_m record;
  v_n record;
  v_status text;
begin
  select * into v_m from public.matches where id = p_match_id;
  for v_n in
    select nn.match_id as id, v_m.winner_id as player
      from public.bracket_nodes bn
      join public.bracket_nodes nn on nn.id = bn.next_node_id
     where bn.match_id = p_match_id and nn.match_id is not null
    union
    select v_m.next_match_id, v_m.winner_id where v_m.next_match_id is not null
    union
    select ln.match_id, case v_m.winner_id when v_m.player1_id then v_m.player2_id
                                           when v_m.player2_id then v_m.player1_id end
      from public.bracket_nodes bn
      join public.bracket_nodes ln on ln.id = bn.loser_next_node_id
     where bn.match_id = p_match_id and ln.match_id is not null
  loop
    select status::text into v_status from public.matches where id = v_n.id for update;
    if v_status not in ('pending', 'scheduled', 'ready') then
      raise exception
        'Le match suivant est deja engage : modifier celui-ci casserait le tableau'
        using errcode = '22023';
    end if;
    update public.matches
       set player1_id = nullif(player1_id, v_n.player),
           player2_id = nullif(player2_id, v_n.player),
           home_player_id = null, room_code = null,
           player1_ready = false, player2_ready = false,
           player1_team_name = null, player2_team_name = null,
           status = 'pending', scheduled_at = null
     where id = v_n.id and v_n.player in (player1_id, player2_id);
  end loop;
end;
$$;
revoke all on function public._unpropagate_match(uuid) from public, anon, authenticated;

-- g) Rejeu.
do $do$
declare
  v_def text := replace(pg_get_functiondef(
    'public.replay_match(uuid,uuid,text,timestamptz)'::regprocedure), E'\r', '');
  v_new text;
begin
  v_new := regexp_replace(v_def, '-- Dé-propager.*?-- Neutraliser',
    E'perform public._unpropagate_match(p_match_id);\n\n  -- Neutraliser');
  if v_new = v_def then raise exception 'replay_match : ancre propagation'; end if;
  v_def := v_new;
  v_new := replace(v_def, E'         room_code     = null,\n',
    E'         room_code     = null,\n         player1_ready = false,\n         player2_ready = false,\n         player1_team_name = null,\n         player2_team_name = null,\n');
  if v_new = v_def then raise exception 'replay_match : ancre remise a zero'; end if;
  v_def := v_new;
  -- Parties de dames précédentes : conservées sous un numéro négatif, le n° 1
  -- redevient libre pour la nouvelle partie.
  v_new := replace(v_def, '  -- Rouvrir la compétition', $b$  update public.draughts_games
     set status = case when status = 'active' then 'aborted' else status end,
         game_number = (select least(min(g.game_number), 0)
                          from public.draughts_games g
                         where g.match_id = p_match_id) - game_number
   where match_id = p_match_id and game_number > 0;

  -- Rouvrir la compétition$b$);
  if v_new = v_def then raise exception 'replay_match : ancre dames'; end if;
  execute v_new;
end;
$do$;

-- h) Arbitrage : litige du bon match, jamais après les gains, et un verdict qui
--    change un résultat déjà acquis corrige aussi le tableau et le classement.
select pg_temp._patch(
  'public.resolve_dispute(uuid,uuid,text,boolean,uuid,integer,integer,uuid)',
  E'  if p_cancel then\n    update public.matches',
$b$  if p_dispute_id is not null and not exists (
    select 1 from public.disputes
     where id = p_dispute_id and match_id = p_match_id) then
    raise exception 'Ce litige ne concerne pas ce match' using errcode = '22023';
  end if;
  if exists (select 1 from public.payouts where competition_id = v_comp) then
    raise exception 'Des gains ont deja ete generes pour cette competition'
      using errcode = '22023';
  end if;
  declare
    v_old public.matches;
  begin
    select * into v_old from public.matches where id = p_match_id;
    if not p_cancel
       and (p_winner_id is null
            or (p_winner_id is distinct from v_old.player1_id
                and p_winner_id is distinct from v_old.player2_id)) then
      raise exception 'Le vainqueur doit etre un des deux joueurs du match'
        using errcode = '22023';
    end if;
    if v_old.status::text in ('completed', 'forfeited', 'cancelled') then
      perform public._unpropagate_match(p_match_id);
      if v_old.status::text = 'completed' then
        perform public._decrement_stats_for_replayed_match(v_old.player1_id,
          v_old.player2_id, v_old.winner_id, v_old.score1, v_old.score2);
      end if;
      update public.competitions set status = 'ongoing', completed_at = null
       where id = v_comp and status = 'completed';
      if found then
        update public.competition_registrations set final_rank = null
         where competition_id = v_comp;
      end if;
      update public.matches
         set status = 'disputed', winner_id = null, score1 = null, score2 = null
       where id = p_match_id;
    end if;
  end;

  if p_cancel then
    update public.matches$b$);

drop function pg_temp._patch(regprocedure, text, text);
