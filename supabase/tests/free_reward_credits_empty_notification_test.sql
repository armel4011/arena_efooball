-- ════════════════════════════════════════════════════════════════════
-- pgTAP — crédits gratuits : notification quand le solde tombe à 0
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(6);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('cb000000-0000-0000-0000-0000000000a1'),('cb000000-0000-0000-0000-0000000000a2');
insert into profiles(id,username,email,country_code,referral_code,role) values
  ('cb000000-0000-0000-0000-0000000000a1','en_a','ena@ci.invalid','GA','ENA1','player'),
  ('cb000000-0000-0000-0000-0000000000a2','en_b','enb@ci.invalid','GA','ENB1','player');
insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution) values
  ('cb000000-0000-0000-0000-00000000c001','FR','efootball','single_elimination','registration_open',now()+interval '1 day',8,0,'XAF','GA',false,10000,'[]');

create temp view empty_notifs as
  select user_id, data from notifications where type = 'free_credit_empty';

-- 5 → 1 : pas encore à 0.
do $$ begin perform _free_credit_move('cb000000-0000-0000-0000-0000000000a1', null, 'admin_adjust', -4, 'test'); end $$;
select is((select count(*)::int from empty_notifs), 0, 'solde 1 : pas de notification');

-- Dernière inscription gratuite : 1 → 0.
insert into competition_registrations(competition_id,player_id,status) values
  ('cb000000-0000-0000-0000-00000000c001','cb000000-0000-0000-0000-0000000000a1','confirmed');
select is((select count(*)::int from empty_notifs
            where user_id='cb000000-0000-0000-0000-0000000000a1'), 1,
  'solde 0 : joueur notifié');
select is((select data->>'route' from empty_notifs
            where user_id='cb000000-0000-0000-0000-0000000000a1'), '/profile/free-credits',
  'la notification ouvre l''historique');

-- 0 → -1 : pas de nouvelle notification.
do $$ begin perform _free_credit_move('cb000000-0000-0000-0000-0000000000a1', null, 'admin_adjust', -1, 'test'); end $$;
select is((select count(*)::int from empty_notifs), 1, 'déjà à 0 : pas de doublon');

-- Remonte puis retombe : nouvelle notification.
do $$ begin perform _free_credit_move('cb000000-0000-0000-0000-0000000000a1', null, 'admin_adjust', 2, 'test'); end $$;
do $$ begin perform _free_credit_move('cb000000-0000-0000-0000-0000000000a1', null, 'admin_adjust', -1, 'test'); end $$;
select is((select count(*)::int from empty_notifs), 2, 'retombé à 0 : renotifié');

-- Un autre joueur dont le solde baisse sans atteindre 0 : rien.
do $$ begin perform _free_credit_move('cb000000-0000-0000-0000-0000000000a2', null, 'admin_adjust', -2, 'test'); end $$;
select is((select count(*)::int from empty_notifs
            where user_id='cb000000-0000-0000-0000-0000000000a2'), 0,
  'solde 3 : pas de notification');

select * from finish();
rollback;
