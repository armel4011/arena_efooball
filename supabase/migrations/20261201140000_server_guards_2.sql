-- Gardes serveur, suite : collecteurs, inscriptions, classement, matchs, preuves.

-- ─── 1. Collecteurs ─────────────────────────────────────────────────
-- L'encours suit TOUTE validation d'un paiement collecteur, quel que soit le
-- validateur (collecteur ou super-admin) : c'est le collecteur qui a l'argent.
create or replace function public.track_collector_outstanding()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.payment_collectors
     set outstanding_local = outstanding_local + new.amount_local,
         is_blocked = (outstanding_local + new.amount_local >= quota_local),
         updated_at = now()
   where id = new.collector_id;
  return new;
end;
$$;

revoke all on function public.track_collector_outstanding()
  from public, anon, authenticated;

drop trigger if exists trg_payments_track_collector on public.payments;
create trigger trg_payments_track_collector
  after update of status on public.payments
  for each row
  when (new.status = 'succeeded'
        and old.status is distinct from 'succeeded'
        and new.collector_id is not null)
  execute function public.track_collector_outstanding();

-- Même RPC, sans le cumul désormais porté par le trigger.
create or replace function public.collector_validate_payment(p_payment_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_payment   public.payments;
  v_collector public.payment_collectors;
begin
  if not public.is_collector() then
    raise exception 'Réservé aux collecteurs' using errcode = '42501';
  end if;

  select * into v_payment from public.payments where id = p_payment_id for update;
  if not found then
    raise exception 'Paiement introuvable' using errcode = 'P0002';
  end if;
  if v_payment.status <> 'awaiting_admin' then
    raise exception 'Ce paiement n''est plus en attente de validation' using errcode = '42501';
  end if;
  if v_payment.collector_id is null then
    raise exception 'Ce paiement n''est rattaché à aucun collecteur' using errcode = '42501';
  end if;

  select * into v_collector
    from public.payment_collectors where id = v_payment.collector_id for update;
  if not found or v_collector.profile_id <> (select auth.uid()) then
    raise exception 'Ce paiement ne relève pas de votre compte' using errcode = '42501';
  end if;
  if not v_collector.is_active then
    raise exception 'Votre compte collecteur est inactif' using errcode = '42501';
  end if;
  if v_collector.is_blocked then
    raise exception 'Quota atteint : effectuez un versement avant de valider de nouveaux paiements'
      using errcode = '42501';
  end if;

  update public.payments
    set status = 'succeeded',
        validated_by_admin_id = (select auth.uid()),
        validated_at = now()
    where id = v_payment.id;
end;
$$;

-- On retire le montant DÉCLARÉ, pas tout l'encours : ce qui a été encaissé
-- depuis la déclaration reste dû.
create or replace function public.validate_collector_remittance(p_remittance_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rem       public.collector_remittances;
  v_collector public.payment_collectors;
  v_left      numeric(15,2);
begin
  select * into v_rem from public.collector_remittances where id = p_remittance_id for update;
  if not found then
    raise exception 'Versement introuvable' using errcode = 'P0002';
  end if;
  if v_rem.status <> 'declared' then
    raise exception 'Versement déjà traité' using errcode = '42501';
  end if;

  select * into v_collector from public.payment_collectors where id = v_rem.collector_id for update;
  if not public.is_super_admin()
     or not public.admin_can_country((select auth.uid()), v_collector.country_code) then
    raise exception 'Réservé au super-admin habilité sur ce pays' using errcode = '42501';
  end if;

  update public.collector_remittances
    set status = 'validated', validated_by = (select auth.uid()), validated_at = now()
    where id = v_rem.id;

  v_left := greatest(0, v_collector.outstanding_local - v_rem.amount_local);
  update public.payment_collectors
    set outstanding_local = v_left,
        is_blocked = (v_left >= quota_local),
        updated_at = now()
    where id = v_collector.id;
end;
$$;

-- Une seule déclaration en attente, même en cas d'appels simultanés.
create unique index if not exists uniq_collector_remittance_declared
  on public.collector_remittances (collector_id)
  where (status = 'declared');

-- ─── 2. Inscriptions ────────────────────────────────────────────────
-- Le client ne s'inscrit que lui-même ; l'inscription payante passe par le
-- trigger de validation de paiement. Aucun écran n'insère ni ne supprime
-- d'inscription pour autrui.
drop policy if exists registrations_insert on public.competition_registrations;
create policy registrations_insert on public.competition_registrations
  for insert to public
  with check (
    (select public.is_super_admin())
    or ((select auth.uid()) = player_id
        and status = 'confirmed'
        and payment_id is null
        and exists (
          select 1 from public.competitions c
           where c.id = competition_registrations.competition_id
             and c.registration_fee = 0::numeric))
  );

drop policy if exists registrations_delete_admin on public.competition_registrations;
create policy registrations_delete_admin on public.competition_registrations
  for delete to public
  using ((select public.is_super_admin()));

-- Lecture sous verrou, hors RLS (une compétition pleine est masquée au joueur).
create or replace function public._registration_refusal(
  p_competition_id uuid, p_player_id uuid
) returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_status text;
  v_n      integer;
  v_max    integer;
begin
  -- Exécutable en RPC par un joueur : elle ne renseigne que sur lui-même.
  if p_player_id is distinct from (select auth.uid()) then
    return 'compte inactif';
  end if;
  select status::text, current_players, max_players
    into v_status, v_n, v_max
    from public.competitions where id = p_competition_id for update;
  if v_status is distinct from 'registration_open' then
    return 'les inscriptions ne sont pas ouvertes';
  end if;
  if v_n >= v_max then
    return 'la competition est complete';
  end if;
  if not exists (
    select 1 from public.profiles
     where id = p_player_id and is_active and not permanent_ban
       and deleted_at is null
  ) then
    return 'compte inactif';
  end if;
  return null;
end;
$$;

-- Appelée par le trigger invoker ci-dessous, donc par le rôle client.
revoke all on function public._registration_refusal(uuid, uuid) from public, anon;
grant execute on function public._registration_refusal(uuid, uuid) to authenticated;

create or replace function public.guard_registrations_insert()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_refusal text;
begin
  if current_user in ('authenticated', 'anon') and not public.is_super_admin() then
    new.final_rank    := null;
    new.registered_at := now();
    v_refusal := public._registration_refusal(new.competition_id, new.player_id);
    if v_refusal is not null then
      raise exception 'Inscription impossible : %', v_refusal using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_registrations_insert()
  from public, anon, authenticated;

drop trigger if exists trg_guard_registrations_insert on public.competition_registrations;
create trigger trg_guard_registrations_insert
  before insert on public.competition_registrations
  for each row execute function public.guard_registrations_insert();

-- Un admin ajuste le rang, jamais l'identité ni le paiement d'une inscription.
create or replace function public.guard_registrations_identity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon')
     and not public.is_super_admin()
     and (to_jsonb(new) - 'final_rank') is distinct from (to_jsonb(old) - 'final_rank')
  then
    raise exception 'Modification interdite : inscription reservee au super-admin'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_registrations_identity()
  from public, anon, authenticated;

drop trigger if exists trg_guard_registrations_identity on public.competition_registrations;
create trigger trg_guard_registrations_identity
  before update on public.competition_registrations
  for each row execute function public.guard_registrations_identity();

-- ─── 3. Matchs à cagnotte : INSERT, DELETE, appariement ─────────────
-- Complète guard_matches_protected_columns, qui ne couvre que les résultats en
-- UPDATE. pg_trigger_depth : l'avancement du bracket (cascade) reste libre.
create or replace function public.guard_matches_prize_admin()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_comp uuid := case when tg_op = 'DELETE' then old.competition_id
                      else new.competition_id end;
begin
  if current_user in ('authenticated', 'anon')
     and not public.is_super_admin()
     and pg_trigger_depth() = 1
     and public.competition_has_prize(v_comp)
  then
    if (tg_op = 'INSERT'
        and (new.winner_id is not null
             or new.score1 is not null
             or new.score2 is not null
             or new.status::text not in ('pending', 'scheduled')))
       or (tg_op = 'DELETE'
           and (old.winner_id is not null
                or old.status::text in ('completed', 'forfeited', 'disputed')))
       or (tg_op = 'UPDATE'
           and (new.player1_id is distinct from old.player1_id
                or new.player2_id is distinct from old.player2_id
                or new.competition_id is distinct from old.competition_id))
    then
      raise exception 'Modification interdite : match a cagnotte reserve au super-admin'
        using errcode = '42501';
    end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

revoke all on function public.guard_matches_prize_admin()
  from public, anon, authenticated;

drop trigger if exists trg_matches_guard_prize_admin on public.matches;
create trigger trg_matches_guard_prize_admin
  before insert or update or delete on public.matches
  for each row execute function public.guard_matches_prize_admin();

-- ─── 4. Classement : pas de clôture sans champion ───────────────────
create or replace function public._final_without_winner(p_competition_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.bracket_nodes bn
      join public.matches m on m.id = bn.match_id
     where bn.competition_id = p_competition_id
       and not bn.is_third_place_match
       and m.winner_id is null
       and bn.round_number = (
         select max(b2.round_number) from public.bracket_nodes b2
          where b2.competition_id = p_competition_id
            and not b2.is_third_place_match)
  );
$$;

revoke all on function public._final_without_winner(uuid)
  from public, anon, authenticated;

-- Réécriture en place (reste du corps inchangé).
do $do$
declare
  v_def text;
  v_new text;
begin
  -- a) Finale sans vainqueur → la compétition reste ouverte, l'admin tranche.
  v_def := pg_get_functiondef('public.finalize_competition_if_complete(uuid)'::regprocedure);
  if v_def not like '%_final_without_winner%' then
    v_new := replace(v_def,
      'perform public.compute_competition_final_ranks(p_competition_id);',
      'if public._final_without_winner(p_competition_id) then
    return;
  end if;

  perform public.compute_competition_final_ranks(p_competition_id);');
    if v_new = v_def then
      raise exception 'finalize_competition_if_complete : ancre introuvable';
    end if;
    execute v_new;
  end if;

  -- b) Rangs remis à zéro avant recalcul : l'index unique (competition_id,
  --    final_rank) rejetait sinon une simple permutation.
  v_def := pg_get_functiondef('public.compute_competition_final_ranks(uuid)'::regprocedure);
  if v_def not like '%set final_rank = null%' then
    v_new := regexp_replace(v_def, 'with parts as \(',
      'update competition_registrations
     set final_rank = null
   where competition_id = p_competition_id and final_rank is not null;

  with parts as (');
    if v_new = v_def then
      raise exception 'compute_competition_final_ranks : ancre introuvable';
    end if;
    execute v_new;
  end if;

  -- c) Liste admin : jamais de secret ni de jeton dans la réponse.
  v_def := pg_get_functiondef(
    'public.admin_filter_users(text,text,text,boolean,boolean,boolean,boolean,integer,uuid[],text[],integer)'::regprocedure);
  if v_def not like '%jsonb_populate_record%' then
    v_new := regexp_replace(v_def, 'SELECT p\.\*\s+FROM public\.profiles p',
      'SELECT q.*
    FROM public.profiles p
    CROSS JOIN LATERAL jsonb_populate_record(p, ''{"totp_secret":null,"backup_codes":null,"last_totp_step":null,"fcm_token":null,"voip_token":null}''::jsonb) q');
    if v_new = v_def then
      raise exception 'admin_filter_users : ancre introuvable';
    end if;
    execute v_new;
  end if;
end;
$do$;

-- Filet : aucun versement tant que la finale n'a pas de vainqueur.
create or replace function public.guard_payouts_champion()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if public._final_without_winner(new.competition_id) then
    raise exception 'Versement impossible : la finale n''a pas de vainqueur'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_payouts_champion()
  from public, anon, authenticated;

drop trigger if exists trg_payouts_guard_champion on public.payouts;
create trigger trg_payouts_guard_champion
  before insert on public.payouts
  for each row execute function public.guard_payouts_champion();

-- ─── 5. Preuves (streams) ───────────────────────────────────────────
-- Les colonnes de preuve viennent des Edge Functions (service_role). Côté
-- client : neutres à l'insertion, liste blanche en modification.
create or replace function public.guard_streams_client_write()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.provider               := 'native_recorder';
    new.url                    := null;
    new.started_at             := now();
    new.ended_at               := null;
    new.egress_id              := null;
    new.storage_path           := null;
    new.expires_at             := null;
    new.proof_sha256           := null;
    new.proof_bytes            := null;
    new.proof_duration_seconds := null;
    new.proof_committed_at     := null;
    new.proof_claimed_at       := null;
    new.proof_uploaded_at      := null;
    new.proof_hash_verified    := null;
    new.capture_status         := null;
    new.capture_note           := null;
    if not public.is_admin() then
      new.is_public := false;
    end if;
    return new;
  end if;

  if (to_jsonb(new) - array['is_active', 'is_public', 'ended_at', 'url'])
     is distinct from
     (to_jsonb(old) - array['is_active', 'is_public', 'ended_at', 'url'])
  then
    raise exception 'Modification interdite : enregistrement reserve au service anti-triche'
      using errcode = '42501';
  end if;

  -- La date de fin pilote la purge : heure serveur, posée une seule fois.
  if new.ended_at is distinct from old.ended_at then
    new.ended_at := coalesce(old.ended_at, now());
  end if;

  -- `url` : uniquement la clé de SON fichier dans le bucket.
  if new.url is distinct from old.url
     and new.url is not null
     and new.url not like old.match_id::text || '/' || old.player_id::text || '/%'
  then
    raise exception 'Modification interdite : chemin d''enregistrement'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_streams_client_write()
  from public, anon, authenticated;

-- Après trg_streams_guard_protected, dont les messages restent prioritaires.
drop trigger if exists trg_streams_guard_protected_client on public.streams;
create trigger trg_streams_guard_protected_client
  before insert or update on public.streams
  for each row execute function public.guard_streams_client_write();
