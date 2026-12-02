-- ════════════════════════════════════════════════════════════════════
-- pgTAP — crédits gratuits : parrainage + transfert (20261202190000)
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(18);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('ca000000-0000-0000-0000-0000000000a1'),('ca000000-0000-0000-0000-0000000000a2'),
  ('ca000000-0000-0000-0000-0000000000a3'),('ca000000-0000-0000-0000-0000000000a4'),
  ('ca000000-0000-0000-0000-0000000000a5'),('ca000000-0000-0000-0000-0000000000a6');
-- a1 parrain · a2 filleul récent · a3 filleul ancien (avant la fonctionnalité)
-- a4 filleul récent (match) · a5 ami de a1 · a6 non-ami
insert into profiles(id,username,email,country_code,referral_code,referred_by,role,created_at) values
  ('ca000000-0000-0000-0000-0000000000a1','rt_a','rta@ci.invalid','GA','RTA1',null,'player',now()),
  ('ca000000-0000-0000-0000-0000000000a2','rt_b','rtb@ci.invalid','GA','RTB1','RTA1','player',now()),
  ('ca000000-0000-0000-0000-0000000000a3','rt_c','rtc@ci.invalid','GA','RTC1','RTA1','player',now()-interval '1 year'),
  ('ca000000-0000-0000-0000-0000000000a4','rt_d','rtd@ci.invalid','GA','RTD1','RTA1','player',now()),
  ('ca000000-0000-0000-0000-0000000000a5','rt_e','rte@ci.invalid','GA','RTE1',null,'player',now()),
  ('ca000000-0000-0000-0000-0000000000a6','rt_f','rtf@ci.invalid','GA','RTF1',null,'player',now());

insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution) values
  ('ca000000-0000-0000-0000-00000000c001','RP','efootball','single_elimination','registration_open',now()+interval '1 day',8,500,'XAF','GA',false,0,'[]'),
  ('ca000000-0000-0000-0000-00000000c002','RM','efootball','single_elimination','ongoing',now(),8,0,'XAF','GA',false,0,'[]');

insert into payments(id,user_id,competition_id,amount_local,currency,provider,status,country_code) values
  ('ca000000-0000-0000-0000-000000000101','ca000000-0000-0000-0000-0000000000a2','ca000000-0000-0000-0000-00000000c001',500,'XAF','mobile_money_manual','awaiting_admin','GA'),
  ('ca000000-0000-0000-0000-000000000102','ca000000-0000-0000-0000-0000000000a3','ca000000-0000-0000-0000-00000000c001',500,'XAF','mobile_money_manual','awaiting_admin','GA');

-- ─── Parrainage ──────────────────────────────────────────────────────
select is((select free_reward_credits from profiles where id='ca000000-0000-0000-0000-0000000000a1'), 5,
  'parrain : 5 au départ, rien tant que le filleul n''a pas joué');
update payments set status='succeeded' where id='ca000000-0000-0000-0000-000000000101';
select is((select free_reward_credits from profiles where id='ca000000-0000-0000-0000-0000000000a1'), 6,
  'filleul : 1er paiement validé → +1 au parrain');
select is((select count(*)::int from notifications
            where user_id='ca000000-0000-0000-0000-0000000000a1' and type='free_credit_referral'), 1,
  'parrain notifié');
update payments set status='refunded' where id='ca000000-0000-0000-0000-000000000101';
update payments set status='succeeded' where id='ca000000-0000-0000-0000-000000000101';
select is((select count(*)::int from free_reward_credit_moves
            where kind='referral_reward' and related_player_id='ca000000-0000-0000-0000-0000000000a2'), 1,
  'une seule récompense par filleul');
update payments set status='succeeded' where id='ca000000-0000-0000-0000-000000000102';
select is((select count(*)::int from free_reward_credit_moves
            where kind='referral_reward' and related_player_id='ca000000-0000-0000-0000-0000000000a3'), 0,
  'parrainage antérieur à la fonctionnalité : pas de récompense');

insert into matches(id,competition_id,round,player1_id,player2_id,status,scheduled_at) values
  ('ca000000-0000-0000-0000-0000000000d1','ca000000-0000-0000-0000-00000000c002',1,'ca000000-0000-0000-0000-0000000000a4','ca000000-0000-0000-0000-0000000000a6','scheduled',now());
select is((select count(*)::int from free_reward_credit_moves
            where kind='referral_reward' and related_player_id='ca000000-0000-0000-0000-0000000000a4'), 0,
  'match seulement programmé : pas encore de récompense');
update matches set status='completed', score1=2, score2=1, winner_id='ca000000-0000-0000-0000-0000000000a4'
 where id='ca000000-0000-0000-0000-0000000000d1';
select is((select count(*)::int from free_reward_credit_moves
            where kind='referral_reward' and related_player_id='ca000000-0000-0000-0000-0000000000a4'), 1,
  'filleul : 1er match terminé → récompense');

-- ─── Transfert ───────────────────────────────────────────────────────
insert into friendships(requester_id,addressee_id,status) values
  ('ca000000-0000-0000-0000-0000000000a1','ca000000-0000-0000-0000-0000000000a5','accepted');

set local role authenticated;
set local request.jwt.claims = '{"sub":"ca000000-0000-0000-0000-0000000000a5","role":"authenticated"}';
select lives_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a1', 2)$$,
  'don de 2 à un ami');
reset role;
select is((select free_reward_credits from profiles where id='ca000000-0000-0000-0000-0000000000a5'), 3,
  'envoyeur : solde débité');
select is((select free_reward_credits from profiles where id='ca000000-0000-0000-0000-0000000000a1'), 9,
  'destinataire : solde crédité (5 + 2 parrainages + 2)');
select is((select count(*)::int from free_reward_credit_moves
            where kind in ('transfer_out','transfer_in')), 2, 'deux mouvements tracés');
select is((select count(*)::int from notifications
            where user_id='ca000000-0000-0000-0000-0000000000a1' and type='free_credit_transfer'), 1,
  'destinataire notifié');

set local role authenticated;
set local request.jwt.claims = '{"sub":"ca000000-0000-0000-0000-0000000000a5","role":"authenticated"}';
select throws_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a6', 1)$$,
  '42501', null, 'non-ami : transfert refusé');
select throws_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a5', 1)$$,
  '22023', null, 'à soi-même : refusé');
select throws_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a1', 4)$$,
  'P0001', null, 'solde insuffisant : refusé');
select throws_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a1', 0)$$,
  '22023', null, 'nombre nul : refusé');
reset role;

update app_config set value = value || '{"cap":10}' where key='free_reward_credits';
set local role authenticated;
set local request.jwt.claims = '{"sub":"ca000000-0000-0000-0000-0000000000a5","role":"authenticated"}';
select throws_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a1', 2)$$,
  'P0001', null, 'plafond du destinataire : refusé');
select lives_ok($$select transfer_free_reward_credits('ca000000-0000-0000-0000-0000000000a1', 1)$$,
  'jusqu''au plafond : accepté');
reset role;

select * from finish();
rollback;
