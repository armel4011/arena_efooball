-- ════════════════════════════════════════════════════════════════════
-- Crédits « compétitions gratuites avec récompense » : notification à 0
-- ════════════════════════════════════════════════════════════════════
-- Quand le solde d'un joueur PASSE de > 0 à <= 0 (dernière inscription
-- gratuite, don, remboursement, correction…), il reçoit une notification qui
-- explique comment en regagner. Une seule par passage à 0 : rester à 0 ou
-- descendre encore ne renotifie pas ; remonter puis retomber, si.
-- ════════════════════════════════════════════════════════════════════

create or replace function public.trg_free_credit_empty_notification()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if old.free_reward_credits > 0 and new.free_reward_credits <= 0 then
    insert into public.notifications (user_id, type, title, body, data)
    values (new.id, 'free_credit_empty',
      'Plus de compétition gratuite',
      'Tu as utilisé toutes tes compétitions gratuites avec récompense. '
        || 'Pour en regagner : inscris-toi à une compétition payante '
        || '(+1 par tranche de 500 F CFA), parraine un ami qui joue (+1) '
        || 'ou demande à un ami de t''en offrir.',
      jsonb_build_object('route', '/profile/free-credits'));
  end if;
  return new;
end;
$$;

revoke all on function public.trg_free_credit_empty_notification()
  from public, anon, authenticated;

drop trigger if exists z_free_credit_empty_notification on public.profiles;
create trigger z_free_credit_empty_notification
  after update of free_reward_credits on public.profiles
  for each row execute function public.trg_free_credit_empty_notification();
