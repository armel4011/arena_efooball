-- ════════════════════════════════════════════════════════════════════
-- pgTAP — crédits gratuits : statistiques super-admin (20261202210000)
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(7);

alter table public.notifications disable trigger trg_notifications_dispatch;

-- Base isolée : on neutralise les joueurs existants (seed) pour compter juste.
update profiles set deleted_at = now() where deleted_at is null and role::text = 'player';

insert into auth.users(id) values
  ('cc000000-0000-0000-0000-0000000000a1'),('cc000000-0000-0000-0000-0000000000a2'),
  ('cc000000-0000-0000-0000-0000000000b1'),('cc000000-0000-0000-0000-0000000000b2'),
  ('cc000000-0000-0000-0000-0000000000a3');
insert into profiles(id,username,email,country_code,referral_code,role) values
  ('cc000000-0000-0000-0000-0000000000a1','st_a','sta@ci.invalid','GA','STA1','player'),
  ('cc000000-0000-0000-0000-0000000000a2','st_b','stb@ci.invalid','GA','STB1','player'),
  ('cc000000-0000-0000-0000-0000000000b1','st_super','sts@ci.invalid','GA','STS1','super_admin'),
  ('cc000000-0000-0000-0000-0000000000b2','st_admin','stm@ci.invalid','GA','STM1','admin'),
  ('cc000000-0000-0000-0000-0000000000a3','st_c','stc@ci.invalid','CM','STC1','player');
-- Admin simple limité au Gabon.
update profiles set admin_allowed_countries = array['GA']
 where id = 'cc000000-0000-0000-0000-0000000000b2';

do $$ begin
  perform _free_credit_move('cc000000-0000-0000-0000-0000000000a2', null, 'admin_adjust', -5, 'test');
  perform _free_credit_move('cc000000-0000-0000-0000-0000000000a1', null, 'admin_adjust', 2, 'test');
end $$;

set local role authenticated;
set local request.jwt.claims = '{"sub":"cc000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok($$select free_reward_credits_stats()$$, '42501', null,
  'joueur : statistiques refusées');

set local request.jwt.claims = '{"sub":"cc000000-0000-0000-0000-0000000000b1","role":"authenticated"}';
select is((free_reward_credits_stats() ->> 'players')::int, 3, 'super-admin : 3 joueurs, tous pays (staff exclu)');
select is((free_reward_credits_stats() ->> 'total_balance')::int, 12, 'solde total = 7 + 0 + 5');
select is((free_reward_credits_stats() ->> 'players_at_zero')::int, 1, 'un joueur à 0');
select is((free_reward_credits_stats() ->> 'admin_30d')::int, -3, 'corrections admin du mois = +2 -5');

set local request.jwt.claims = '{"sub":"cc000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select is((free_reward_credits_stats() ->> 'players')::int, 2, 'admin simple : seulement ses pays (GA)');
select is((free_reward_credits_stats() ->> 'total_balance')::int, 7, 'admin simple : solde de ses pays');
reset role;

select * from finish();
rollback;
