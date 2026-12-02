-- ════════════════════════════════════════════════════════════════════
-- Crédits « compétitions gratuites avec récompense » : parrainage + transfert
-- ════════════════════════════════════════════════════════════════════
-- Parrainage : +1 crédit au parrain par filleul ENGAGÉ — premier match
-- terminé (`completed`) ou premier paiement validé (`succeeded`). Une seule
-- fois par filleul (index unique). Non rétroactif : seuls les filleuls dont le
-- compte est créé après cette migration comptent (`referral_since`). Le
-- plafond s'applique.
--
-- Transfert : un joueur donne N crédits à un AMI accepté (non bloqué, actif).
-- Refusé si son solde est insuffisant ou si le destinataire dépasserait le
-- plafond. Deux mouvements tracés (transfer_out / transfer_in) + notification.
-- ════════════════════════════════════════════════════════════════════

-- ─── 1. Historique : nouveaux types + joueur lié ─────────────────────
alter table public.free_reward_credit_moves
  add column if not exists related_player_id uuid
    references public.profiles on delete set null;

alter table public.free_reward_credit_moves
  drop constraint if exists free_reward_credit_moves_kind_check;
alter table public.free_reward_credit_moves
  add constraint free_reward_credit_moves_kind_check check (kind in (
    'initial_grant', 'free_consume', 'free_refund', 'paid_earn',
    'paid_reverse', 'admin_adjust',
    'referral_reward',  -- filleul engagé (related_player_id = filleul)
    'transfer_out',     -- don à un ami (related_player_id = destinataire)
    'transfer_in'       -- reçu d'un ami (related_player_id = envoyeur)
  ));

-- Une seule récompense par filleul, quoi qu'il arrive (courses comprises).
create unique index if not exists uq_free_credit_referral_per_referee
  on public.free_reward_credit_moves (related_player_id)
  where kind = 'referral_reward';

-- Les parrainages comptent à partir de maintenant.
update public.app_config
   set value = value || jsonb_build_object('referral_since', now())
 where key = 'free_reward_credits' and not (value ? 'referral_since');

-- Écriture atomique solde + historique, avec joueur lié.
create or replace function public._free_credit_move_rel(
  p_player uuid, p_kind text, p_delta integer, p_related uuid, p_note text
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
    return null;
  end if;
  insert into public.free_reward_credit_moves
    (player_id, kind, delta, balance_after, note, created_by, related_player_id)
  values (p_player, p_kind, p_delta, v_balance, p_note, auth.uid(), p_related);
  return v_balance;
end;
$$;

revoke all on function public._free_credit_move_rel(uuid, text, integer, uuid, text)
  from public, anon, authenticated;

-- ─── 2. Récompense de parrainage ─────────────────────────────────────
create or replace function public._free_credit_referral_check(p_referee uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_code     text;
  v_created  timestamptz;
  v_since    timestamptz;
  v_sponsor  uuid;
  v_balance  integer;
  v_cap      integer;
  v_gain     integer;
  v_name     text;
begin
  if p_referee is null
     or exists (select 1 from public.free_reward_credit_moves
                 where kind = 'referral_reward' and related_player_id = p_referee)
  then
    return;
  end if;

  select referred_by, created_at, username into v_code, v_created, v_name
    from public.profiles where id = p_referee and is_active;
  if v_code is null or v_code = '' then
    return;
  end if;

  select (value ->> 'referral_since')::timestamptz into v_since
    from public.app_config where key = 'free_reward_credits';
  if v_since is null or v_created < v_since then
    return;  -- parrainage antérieur à la fonctionnalité
  end if;

  select id, free_reward_credits into v_sponsor, v_balance
    from public.profiles
   where referral_code = v_code and id <> p_referee and is_active
     and deleted_at is null
   for update;
  if v_sponsor is null then
    return;
  end if;

  v_cap  := public._free_credit_setting('cap', 20);
  v_gain := 1;
  if v_cap > 0 then
    v_gain := least(v_gain, greatest(v_cap - v_balance, 0));
  end if;

  begin
    perform public._free_credit_move_rel(v_sponsor, 'referral_reward', v_gain,
      p_referee, 'filleul engage');
  exception when unique_violation then
    return;  -- récompense déjà accordée par une transaction concurrente
  end;

  if v_gain > 0 then
    insert into public.notifications (user_id, type, title, body, data)
    values (v_sponsor, 'free_credit_referral',
      'Compétition gratuite gagnée',
      'Ton filleul ' || coalesce(v_name, '') || ' a joué : tu gagnes 1 compétition gratuite avec récompense.',
      jsonb_build_object('route', '/profile/free-credits'));
  end if;
end;
$$;

revoke all on function public._free_credit_referral_check(uuid) from public, anon, authenticated;

-- Premier paiement validé : branché sur le trigger paiement existant.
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
  if new.status = 'succeeded' and old.status is distinct from 'succeeded' then
    perform public._free_credit_referral_check(new.user_id);
  end if;
  return new;
end;
$$;

-- Premier match terminé.
create or replace function public.trg_free_credit_on_match()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.status::text = 'completed' and old.status::text is distinct from 'completed' then
    perform public._free_credit_referral_check(new.player1_id);
    perform public._free_credit_referral_check(new.player2_id);
  end if;
  return new;
end;
$$;

revoke all on function public.trg_free_credit_on_match() from public, anon, authenticated;

drop trigger if exists z_free_credit_match on public.matches;
create trigger z_free_credit_match
  after update of status on public.matches
  for each row execute function public.trg_free_credit_on_match();

-- ─── 3. Transfert à un ami ───────────────────────────────────────────
create or replace function public.transfer_free_reward_credits(
  p_to uuid, p_amount integer
) returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me        uuid := auth.uid();
  v_my_bal    integer;
  v_to_bal    integer;
  v_cap       integer;
  v_my_name   text;
  v_left      integer;
begin
  if v_me is null then
    raise exception 'Connexion requise' using errcode = '42501';
  end if;
  if p_amount is null or p_amount < 1 or p_amount > 1000 then
    raise exception 'Nombre invalide' using errcode = '22023';
  end if;
  if p_to is null or p_to = v_me then
    raise exception 'Destinataire invalide' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.friendships f
     where f.status = 'accepted' and f.blocked_by is null
       and ((f.requester_id = v_me and f.addressee_id = p_to)
         or (f.requester_id = p_to and f.addressee_id = v_me))
  ) then
    raise exception 'Transfert impossible : ce joueur n''est pas ton ami'
      using errcode = '42501';
  end if;

  -- Verrous dans un ordre fixe : pas d'interblocage entre deux dons croisés.
  perform 1 from public.profiles where id in (v_me, p_to) order by id for update;

  select free_reward_credits, username into v_my_bal, v_my_name
    from public.profiles
   where id = v_me and is_active and not permanent_ban and deleted_at is null;
  if not found then
    raise exception 'Compte inactif' using errcode = '42501';
  end if;
  select free_reward_credits into v_to_bal
    from public.profiles
   where id = p_to and is_active and not permanent_ban and deleted_at is null;
  if not found then
    raise exception 'Transfert impossible : compte du destinataire inactif'
      using errcode = '42501';
  end if;

  if v_my_bal < p_amount then
    raise exception 'Transfert impossible : solde insuffisant (%)', greatest(v_my_bal, 0)
      using errcode = 'P0001';
  end if;
  v_cap := public._free_credit_setting('cap', 20);
  if v_cap > 0 and v_to_bal + p_amount > v_cap then
    raise exception 'Transfert impossible : ton ami ne peut recevoir que % au maximum',
      greatest(v_cap - v_to_bal, 0)
      using errcode = 'P0001';
  end if;

  v_left := public._free_credit_move_rel(v_me, 'transfer_out', -p_amount, p_to, null);
  perform public._free_credit_move_rel(p_to, 'transfer_in', p_amount, v_me, null);

  insert into public.notifications (user_id, type, title, body, data)
  values (p_to, 'free_credit_transfer', 'Cadeau reçu',
    coalesce(v_my_name, 'Un ami') || ' t''a donné ' || p_amount
      || case when p_amount > 1 then ' compétitions gratuites avec récompense.'
              else ' compétition gratuite avec récompense.' end,
    jsonb_build_object('route', '/profile/free-credits', 'from', v_me));

  return v_left;
end;
$$;

revoke all on function public.transfer_free_reward_credits(uuid, integer) from public, anon;
grant execute on function public.transfer_free_reward_credits(uuid, integer) to authenticated;
