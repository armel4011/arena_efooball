-- ════════════════════════════════════════════════════════════════════
-- Crédits « compétitions gratuites avec récompense » : statistiques
-- admin (tableau de bord)
-- ════════════════════════════════════════════════════════════════════
-- Vue d'ensemble : solde total en circulation, joueurs avec / sans crédit,
-- et mouvements des 30 derniers jours par origine. Comptes supprimés et
-- staff exclus (joueurs uniquement). Super-admin : tous les pays ; admin
-- simple : seulement les joueurs de ses pays autorisés (admin_can_country).
-- ════════════════════════════════════════════════════════════════════

create or replace function public.free_reward_credits_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v jsonb;
begin
  if not public.is_admin() then
    raise exception 'Reserve aux admins' using errcode = '42501';
  end if;

  with players as (
    select id, free_reward_credits as bal
      from public.profiles
     where role::text = 'player' and deleted_at is null
       and (public.is_super_admin()
            or public.admin_can_country(auth.uid(), country_code))
  ),
  moves as (
    select m.kind, m.delta
      from public.free_reward_credit_moves m
      join players p on p.id = m.player_id
     where m.created_at >= now() - interval '30 days'
  )
  select jsonb_build_object(
    'players',          (select count(*) from players),
    'total_balance',    (select coalesce(sum(greatest(bal, 0)), 0) from players),
    'players_with',     (select count(*) from players where bal > 0),
    'players_at_zero',  (select count(*) from players where bal <= 0),
    'consumed_30d',     (select coalesce(-sum(delta), 0) from moves
                          where kind in ('free_consume', 'free_refund')),
    'earned_paid_30d',  (select coalesce(sum(delta), 0) from moves
                          where kind in ('paid_earn', 'paid_reverse')),
    'referral_30d',     (select coalesce(sum(delta), 0) from moves
                          where kind = 'referral_reward'),
    'transferred_30d',  (select coalesce(sum(delta), 0) from moves
                          where kind = 'transfer_in'),
    'admin_30d',        (select coalesce(sum(delta), 0) from moves
                          where kind = 'admin_adjust')
  ) into v;
  return v;
end;
$$;

revoke all on function public.free_reward_credits_stats() from public, anon;
grant execute on function public.free_reward_credits_stats() to authenticated;
