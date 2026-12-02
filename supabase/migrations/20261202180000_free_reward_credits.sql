-- ════════════════════════════════════════════════════════════════════
-- Crédits « compétitions gratuites avec récompense »
-- ════════════════════════════════════════════════════════════════════
-- Règle :
--   • Chaque joueur démarre avec N crédits (app_config, 5 par défaut),
--     joueurs existants compris.
--   • S'inscrire à une compétition GRATUITE AVEC RÉCOMPENSE
--     (registration_fee = 0 et competition_has_prize) consomme 1 crédit ;
--     sans crédit, l'inscription d'un joueur est refusée par le serveur.
--   • Une inscription PAYANTE confirmée (paiement `succeeded`) rapporte
--     ceil(frais / 500) crédits (au moins 1), dans la limite d'un plafond
--     réglable (app_config, 20 par défaut ; 0 = sans plafond).
--   • Crédit gratuit rendu si la compétition est annulée ou si l'inscription
--     quitte l'état `confirmed` / est supprimée ; crédits payants retirés si
--     le paiement est remboursé (le solde peut alors devenir négatif).
--
-- Mécanique : un historique (`free_reward_credit_moves`) + un solde dénormalisé
-- (`profiles.free_reward_credits`), toujours modifiés ensemble par
-- `_free_credit_move`. `_free_credit_sync(joueur, compétition)` est idempotent :
-- il compare l'état voulu (consommé / gagné) à l'état déjà inscrit dans
-- l'historique et n'écrit que la différence. Il est appelé par les triggers
-- AFTER sur les inscriptions, les paiements et les compétitions, ce qui le
-- rend sûr face aux INSERT … ON CONFLICT DO UPDATE (on_payment_validated).
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Réglages ─────────────────────────────────────────────────────
insert into public.app_config (key, value, description)
values ('free_reward_credits', '{"initial": 5, "cap": 20}'::jsonb,
        'Crédits compétitions gratuites avec récompense : solde de départ et plafond (0 = sans plafond).')
on conflict (key) do nothing;

create or replace function public._free_credit_setting(p_name text, p_default integer)
returns integer
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select case when value ? p_name
                 then greatest((value ->> p_name)::integer, 0) end
       from public.app_config where key = 'free_reward_credits'),
    p_default);
$$;

revoke all on function public._free_credit_setting(text, integer) from public, anon, authenticated;

-- ─── 2. Solde + historique ───────────────────────────────────────────
alter table public.profiles
  add column if not exists free_reward_credits integer not null default 5;

comment on column public.profiles.free_reward_credits is
  'Solde de crédits « compétition gratuite avec récompense ». Écrit uniquement par le serveur (_free_credit_move).';

grant select (free_reward_credits) on public.profiles to authenticated;

create table if not exists public.free_reward_credit_moves (
  id             uuid primary key default gen_random_uuid(),
  player_id      uuid not null references public.profiles on delete cascade,
  -- Pas de FK : l'historique doit survivre à la suppression d'une compétition.
  competition_id uuid,
  kind           text not null check (kind in (
    'initial_grant',   -- solde de départ
    'free_consume',    -- inscription à une gratuite avec récompense
    'free_refund',     -- crédit gratuit rendu (annulation / retrait)
    'paid_earn',       -- inscription payante confirmée
    'paid_reverse',    -- paiement remboursé
    'admin_adjust'     -- correction manuelle super-admin
  )),
  delta          integer not null,
  balance_after  integer not null,
  note           text,
  created_by     uuid,
  created_at     timestamptz not null default now()
);

comment on table public.free_reward_credit_moves is
  'Historique des mouvements de crédits « compétition gratuite avec récompense ».';

create index if not exists idx_free_credit_moves_player
  on public.free_reward_credit_moves (player_id, created_at desc);
create index if not exists idx_free_credit_moves_player_comp
  on public.free_reward_credit_moves (player_id, competition_id);

alter table public.free_reward_credit_moves enable row level security;

revoke all on public.free_reward_credit_moves from anon, authenticated;
grant select on public.free_reward_credit_moves to authenticated;

drop policy if exists free_credit_moves_select on public.free_reward_credit_moves;
create policy free_credit_moves_select on public.free_reward_credit_moves
  for select to authenticated
  using (player_id = (select auth.uid()) or (select public.is_admin()));

-- ─── 3. Écriture atomique solde + historique ─────────────────────────
create or replace function public._free_credit_move(
  p_player uuid, p_competition uuid, p_kind text, p_delta integer, p_note text default null
) returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_balance integer;
begin
  update public.profiles
     set free_reward_credits = free_reward_credits + p_delta
   where id = p_player
  returning free_reward_credits into v_balance;
  if not found then
    return null;  -- profil en cours de suppression : rien à tracer
  end if;
  insert into public.free_reward_credit_moves
    (player_id, competition_id, kind, delta, balance_after, note, created_by)
  values (p_player, p_competition, p_kind, p_delta, v_balance, p_note, auth.uid());
  return v_balance;
end;
$$;

revoke all on function public._free_credit_move(uuid, uuid, text, integer, text)
  from public, anon, authenticated;

-- ─── 4. Barème ───────────────────────────────────────────────────────
-- 0-500 → 1 ; 501-1000 → 2 ; 1001-1500 → 3 ; … (frais > 0 uniquement).
create or replace function public.free_credits_for_fee(p_fee numeric)
returns integer
language sql
immutable
set search_path = public, pg_temp
as $$
  select case when coalesce(p_fee, 0) <= 0 then 0
              else greatest(1, ceil(p_fee / 500.0)::integer) end;
$$;

grant execute on function public.free_credits_for_fee(numeric) to authenticated;

-- Compétition gratuite avec récompense ?
create or replace function public.is_free_reward_competition(p_competition_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.competitions c
     where c.id = p_competition_id and coalesce(c.registration_fee, 0) = 0
  ) and public.competition_has_prize(p_competition_id);
$$;

revoke all on function public.is_free_reward_competition(uuid) from public, anon;
grant execute on function public.is_free_reward_competition(uuid) to authenticated;

-- ─── 5. Réconciliation idempotente d'un couple (joueur, compétition) ─
create or replace function public._free_credit_sync(
  p_player uuid, p_competition uuid, p_strict boolean
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reg_status  text;
  v_comp_status text;
  v_fee         numeric;
  v_balance     integer;
  v_cap         integer;
  v_consumed    integer;
  v_earned      integer;
  v_last_earn   integer;
  v_want_free   boolean;
  v_want_paid   boolean;
  v_gain        integer;
begin
  -- Verrou du solde : sérialise les inscriptions concurrentes d'un joueur.
  select free_reward_credits into v_balance
    from public.profiles where id = p_player for update;
  if not found then
    return;
  end if;

  select status into v_reg_status
    from public.competition_registrations
   where competition_id = p_competition and player_id = p_player;
  select status::text, registration_fee into v_comp_status, v_fee
    from public.competitions where id = p_competition;

  select coalesce(sum(case kind when 'free_consume' then 1 when 'free_refund' then -1 end), 0),
         coalesce(sum(case kind when 'paid_earn' then 1 when 'paid_reverse' then -1 end), 0)
    into v_consumed, v_earned
    from public.free_reward_credit_moves
   where player_id = p_player and competition_id = p_competition;

  -- ── Crédit gratuit ──
  -- coalesce : inscription absente (supprimée) ⇒ false, jamais NULL.
  v_want_free := coalesce(
                   v_reg_status = 'confirmed'
                   and v_comp_status is distinct from 'cancelled'
                   and coalesce(v_fee, 0) = 0
                   and public.competition_has_prize(p_competition),
                   false);

  if v_want_free and v_consumed <= 0 then
    if v_balance > 0 then
      v_balance := public._free_credit_move(p_player, p_competition, 'free_consume', -1);
    elsif p_strict then
      raise exception 'Inscription impossible : plus de competition gratuite avec recompense disponible. Inscris-toi a une competition payante pour en regagner.'
        using errcode = '42501';
    end if;
    -- Inscription posée par le service / un super-admin sans crédit : tolérée,
    -- rien n'est consommé.
  elsif not v_want_free and v_consumed > 0 then
    v_balance := public._free_credit_move(p_player, p_competition, 'free_refund', 1);
  end if;

  -- ── Crédits gagnés par une inscription payante ──
  v_want_paid := coalesce(
                   v_reg_status = 'confirmed'
                   and coalesce(v_fee, 0) > 0
                   and exists (select 1 from public.payments p
                                where p.user_id = p_player
                                  and p.competition_id = p_competition
                                  and p.status = 'succeeded'),
                   false);

  if v_want_paid and v_earned <= 0 then
    v_cap  := public._free_credit_setting('cap', 20);
    v_gain := public.free_credits_for_fee(v_fee);
    if v_cap > 0 then
      v_gain := least(v_gain, greatest(v_cap - v_balance, 0));
    end if;
    perform public._free_credit_move(p_player, p_competition, 'paid_earn', v_gain,
      format('frais %s', v_fee));
  elsif not v_want_paid and v_earned > 0 then
    select delta into v_last_earn
      from public.free_reward_credit_moves
     where player_id = p_player and competition_id = p_competition and kind = 'paid_earn'
     order by created_at desc, id desc limit 1;
    perform public._free_credit_move(p_player, p_competition, 'paid_reverse',
      -coalesce(v_last_earn, 0), 'paiement rembourse');
  end if;
end;
$$;

revoke all on function public._free_credit_sync(uuid, uuid, boolean)
  from public, anon, authenticated;

-- Appelant « client » = rôle JWT authenticated/anon hors super-admin. On lit le
-- GUC `role` (SET ROLE de PostgREST), car current_user vaut le propriétaire
-- dans une fonction SECURITY DEFINER.
create or replace function public._free_credit_strict_caller()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(current_setting('role', true), '') in ('authenticated', 'anon')
         and not public.is_super_admin();
$$;

revoke all on function public._free_credit_strict_caller() from public, anon, authenticated;

-- ─── 6. Triggers ─────────────────────────────────────────────────────
create or replace function public.trg_free_credit_on_registration()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'DELETE' then
    perform public._free_credit_sync(old.player_id, old.competition_id, false);
    return old;
  end if;
  if tg_op = 'UPDATE' and (old.player_id, old.competition_id)
       is distinct from (new.player_id, new.competition_id) then
    perform public._free_credit_sync(old.player_id, old.competition_id, false);
  end if;
  perform public._free_credit_sync(new.player_id, new.competition_id,
                                   public._free_credit_strict_caller());
  return new;
end;
$$;

revoke all on function public.trg_free_credit_on_registration() from public, anon, authenticated;

drop trigger if exists trg_free_credit_registration on public.competition_registrations;
create trigger trg_free_credit_registration
  after insert or update of status, player_id, competition_id or delete
  on public.competition_registrations
  for each row execute function public.trg_free_credit_on_registration();

create or replace function public.trg_free_credit_on_payment()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.status is distinct from old.status
     and (new.status = 'succeeded' or old.status = 'succeeded') then
    perform public._free_credit_sync(new.user_id, new.competition_id, false);
  end if;
  return new;
end;
$$;

revoke all on function public.trg_free_credit_on_payment() from public, anon, authenticated;

-- Nom en « z » : passe après trg_payment_validated_insert_registration.
drop trigger if exists z_free_credit_payment on public.payments;
create trigger z_free_credit_payment
  after update of status on public.payments
  for each row execute function public.trg_free_credit_on_payment();

create or replace function public.trg_free_credit_on_competition()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  r record;
begin
  if (new.status::text = 'cancelled') is distinct from (old.status::text = 'cancelled') then
    for r in select player_id from public.competition_registrations
              where competition_id = new.id
    loop
      perform public._free_credit_sync(r.player_id, new.id, false);
    end loop;
  end if;
  return new;
end;
$$;

revoke all on function public.trg_free_credit_on_competition() from public, anon, authenticated;

drop trigger if exists z_free_credit_competition on public.competitions;
create trigger z_free_credit_competition
  after update of status on public.competitions
  for each row execute function public.trg_free_credit_on_competition();

-- Solde de départ : imposé par le serveur, quoi qu'envoie le client.
create or replace function public.guard_profiles_free_credits_insert()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  new.free_reward_credits := public._free_credit_setting('initial', 5);
  return new;
end;
$$;

revoke all on function public.guard_profiles_free_credits_insert() from public, anon, authenticated;

drop trigger if exists trg_guard_profiles_free_credits_insert on public.profiles;
create trigger trg_guard_profiles_free_credits_insert
  before insert on public.profiles
  for each row execute function public.guard_profiles_free_credits_insert();

create or replace function public.trg_free_credit_initial_grant()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.free_reward_credit_moves
    (player_id, kind, delta, balance_after, note)
  values (new.id, 'initial_grant', new.free_reward_credits, new.free_reward_credits,
          'creation du compte');
  return new;
end;
$$;

revoke all on function public.trg_free_credit_initial_grant() from public, anon, authenticated;

drop trigger if exists trg_free_credit_initial_grant on public.profiles;
create trigger trg_free_credit_initial_grant
  after insert on public.profiles
  for each row execute function public.trg_free_credit_initial_grant();

-- Le solde n'est jamais modifiable en direct par un client (même admin).
create or replace function public.guard_profiles_free_credits_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon')
     and new.free_reward_credits is distinct from old.free_reward_credits then
    raise exception 'Modification interdite : le solde de competitions gratuites est gere par le serveur'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_profiles_free_credits_update() from public, anon, authenticated;

drop trigger if exists trg_guard_profiles_free_credits_update on public.profiles;
create trigger trg_guard_profiles_free_credits_update
  before update of free_reward_credits on public.profiles
  for each row execute function public.guard_profiles_free_credits_update();

-- ─── 7. Pré-contrôle côté inscription (message clair avant l'INSERT) ─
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
  if public.is_free_reward_competition(p_competition_id)
     and coalesce((select free_reward_credits from public.profiles
                     where id = p_player_id), 0) <= 0
  then
    return 'plus de competition gratuite avec recompense disponible';
  end if;
  return null;
end;
$$;

revoke all on function public._registration_refusal(uuid, uuid) from public, anon;
grant execute on function public._registration_refusal(uuid, uuid) to authenticated;

-- ─── 8. Super-admin : réglages + correction manuelle ─────────────────
create or replace function public.set_free_reward_credit_settings(
  p_initial integer, p_cap integer
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Reserve au super-admin' using errcode = '42501';
  end if;
  if p_initial is null or p_initial < 0 or p_initial > 1000
     or p_cap is null or p_cap < 0 or p_cap > 1000 then
    raise exception 'Valeurs invalides' using errcode = '22023';
  end if;
  insert into public.app_config (key, value, description)
  values ('free_reward_credits', jsonb_build_object('initial', p_initial, 'cap', p_cap),
          'Crédits compétitions gratuites avec récompense : solde de départ et plafond (0 = sans plafond).')
  on conflict (key) do update set value = excluded.value;
end;
$$;

revoke all on function public.set_free_reward_credit_settings(integer, integer) from public, anon;
grant execute on function public.set_free_reward_credit_settings(integer, integer) to authenticated;

create or replace function public.get_free_reward_credit_settings()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'initial', public._free_credit_setting('initial', 5),
    'cap',     public._free_credit_setting('cap', 20));
$$;

revoke all on function public.get_free_reward_credit_settings() from public, anon;
grant execute on function public.get_free_reward_credit_settings() to authenticated;

create or replace function public.admin_adjust_free_reward_credits(
  p_player uuid, p_delta integer, p_note text
) returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Reserve au super-admin' using errcode = '42501';
  end if;
  if p_delta is null or p_delta = 0 or abs(p_delta) > 1000 then
    raise exception 'Valeur invalide' using errcode = '22023';
  end if;
  perform 1 from public.profiles where id = p_player for update;
  return public._free_credit_move(p_player, null, 'admin_adjust', p_delta,
                                  nullif(trim(coalesce(p_note, '')), ''));
end;
$$;

revoke all on function public.admin_adjust_free_reward_credits(uuid, integer, text) from public, anon;
grant execute on function public.admin_adjust_free_reward_credits(uuid, integer, text) to authenticated;

-- ─── 9. Joueurs existants : 5 crédits chacun (décision produit) ──────
-- La colonne a été créée avec la valeur par défaut 5 ; on trace le don.
insert into public.free_reward_credit_moves (player_id, kind, delta, balance_after, note)
select p.id, 'initial_grant', p.free_reward_credits, p.free_reward_credits,
       'dotation des comptes existants'
  from public.profiles p
 where not exists (select 1 from public.free_reward_credit_moves m
                    where m.player_id = p.id and m.kind = 'initial_grant');
