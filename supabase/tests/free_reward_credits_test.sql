-- ════════════════════════════════════════════════════════════════════
-- pgTAP — crédits « compétitions gratuites avec récompense » (20261202180000)
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(36);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('c9000000-0000-0000-0000-0000000000a1'),('c9000000-0000-0000-0000-0000000000a2'),
  ('c9000000-0000-0000-0000-0000000000a3'),('c9000000-0000-0000-0000-0000000000a4'),
  ('c9000000-0000-0000-0000-0000000000b1'),('c9000000-0000-0000-0000-0000000000b2');
insert into profiles(id,username,email,country_code,referral_code,role,free_reward_credits) values
  ('c9000000-0000-0000-0000-0000000000a1','fr_a','fra@ci.invalid','GA','FRA1','player',99),
  ('c9000000-0000-0000-0000-0000000000a2','fr_b','frb@ci.invalid','GA','FRB1','player',99),
  ('c9000000-0000-0000-0000-0000000000a3','fr_c','frc@ci.invalid','GA','FRC1','player',99),
  ('c9000000-0000-0000-0000-0000000000a4','fr_d','frd@ci.invalid','GA','FRD1','player',99),
  ('c9000000-0000-0000-0000-0000000000b1','fr_admin','fre@ci.invalid','GA','FRE1','admin',99),
  ('c9000000-0000-0000-0000-0000000000b2','fr_super','frf@ci.invalid','GA','FRF1','super_admin',99);

-- c1 gratuite à récompense · c2 amicale (sans récompense) · c3 payante 1000 ·
-- c4 payante 2000 · c5 gratuite à récompense (récompense dans la répartition).
insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution) values
  ('c9000000-0000-0000-0000-00000000c001','FR','efootball','single_elimination','registration_open',now()+interval '1 day',8,0,'XAF','GA',false,10000,'[]'),
  ('c9000000-0000-0000-0000-00000000c002','AM','efootball','single_elimination','registration_open',now()+interval '1 day',8,0,'XAF','GA',false,0,'[]'),
  ('c9000000-0000-0000-0000-00000000c003','P1','efootball','single_elimination','registration_open',now()+interval '1 day',8,1000,'XAF','GA',false,0,'[]'),
  ('c9000000-0000-0000-0000-00000000c004','P2','efootball','single_elimination','registration_open',now()+interval '1 day',8,2000,'XAF','GA',false,0,'[]'),
  ('c9000000-0000-0000-0000-00000000c005','FR2','efootball','single_elimination','registration_open',now()+interval '1 day',8,0,'XAF','GA',false,0,'[5000]');

-- ─── Barème ──────────────────────────────────────────────────────────
select is(free_credits_for_fee(0), 0, 'barème : gratuit → 0');
select is(free_credits_for_fee(1), 1, 'barème : 1 F → 1');
select is(free_credits_for_fee(500), 1, 'barème : 500 F → 1');
select is(free_credits_for_fee(501), 2, 'barème : 501 F → 2');
select is(free_credits_for_fee(1000), 2, 'barème : 1000 F → 2');
select is(free_credits_for_fee(1001), 3, 'barème : 1001 F → 3');
select is(free_credits_for_fee(2000), 4, 'barème : 2000 F → 4');
select is(free_credits_for_fee(2001), 5, 'barème : 2001 F → 5');

-- ─── Solde de départ ─────────────────────────────────────────────────
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a1'), 5,
  'départ : 5 crédits imposés par le serveur (valeur client ignorée)');
select is((select count(*)::int from free_reward_credit_moves
            where player_id='c9000000-0000-0000-0000-0000000000a1' and kind='initial_grant'), 1,
  'départ : dotation tracée dans l''historique');
select ok(is_free_reward_competition('c9000000-0000-0000-0000-00000000c005'),
  'récompense dans la répartition = gratuite avec récompense');
select ok(not is_free_reward_competition('c9000000-0000-0000-0000-00000000c002'),
  'amicale ≠ gratuite avec récompense');

-- ─── Le client ne touche pas au solde ───────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"c9000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok($$update profiles set free_reward_credits=50 where id='c9000000-0000-0000-0000-0000000000a1'$$,
  '42501', null, 'joueur : ne peut pas modifier son solde');

-- ─── Consommation ────────────────────────────────────────────────────
select lives_ok($$insert into competition_registrations(competition_id,player_id,status)
  values ('c9000000-0000-0000-0000-00000000c001','c9000000-0000-0000-0000-0000000000a1','confirmed')$$,
  'joueur : inscription à une gratuite avec récompense');
select lives_ok($$insert into competition_registrations(competition_id,player_id,status)
  values ('c9000000-0000-0000-0000-00000000c002','c9000000-0000-0000-0000-0000000000a1','confirmed')$$,
  'joueur : inscription à une amicale');
reset role;
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a1'), 4,
  '1 crédit consommé par la gratuite, rien par l''amicale');

-- Joueur sans crédit : refus serveur, message clair.
set local role authenticated;
set local request.jwt.claims = '{"sub":"c9000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok($$select admin_adjust_free_reward_credits('c9000000-0000-0000-0000-0000000000a2', -5, 'test')$$,
  'super-admin : correction manuelle');
reset role;
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a2'), 0,
  'super-admin : correction manuelle appliquée');
set local role authenticated;
set local request.jwt.claims = '{"sub":"c9000000-0000-0000-0000-0000000000a2","role":"authenticated"}';
select is(_registration_refusal('c9000000-0000-0000-0000-00000000c001','c9000000-0000-0000-0000-0000000000a2'),
  'plus de competition gratuite avec recompense disponible', 'pré-contrôle : motif lisible');
select throws_ok($$insert into competition_registrations(competition_id,player_id,status)
  values ('c9000000-0000-0000-0000-00000000c001','c9000000-0000-0000-0000-0000000000a2','confirmed')$$,
  '42501', null, 'joueur sans crédit : inscription refusée');
select lives_ok($$insert into competition_registrations(competition_id,player_id,status)
  values ('c9000000-0000-0000-0000-00000000c002','c9000000-0000-0000-0000-0000000000a2','confirmed')$$,
  'joueur sans crédit : l''amicale reste ouverte');
select is((select count(*)::int from free_reward_credit_moves
            where player_id='c9000000-0000-0000-0000-0000000000a1'), 0,
  'historique : un joueur ne voit pas celui d''un autre');
select throws_ok($$select admin_adjust_free_reward_credits('c9000000-0000-0000-0000-0000000000a2', 3, 'x')$$,
  '42501', null, 'joueur : pas de correction manuelle');
select throws_ok($$select set_free_reward_credit_settings(5, 0)$$,
  '42501', null, 'joueur : pas de modification des réglages');
reset role;

-- ─── Gain par inscription payante (paiement validé) ─────────────────
insert into payments(id,user_id,competition_id,amount_local,currency,provider,status,country_code) values
  ('c9000000-0000-0000-0000-000000000101','c9000000-0000-0000-0000-0000000000a2','c9000000-0000-0000-0000-00000000c003',1000,'XAF','mobile_money_manual','awaiting_admin','GA'),
  ('c9000000-0000-0000-0000-000000000102','c9000000-0000-0000-0000-0000000000a3','c9000000-0000-0000-0000-00000000c004',2000,'XAF','mobile_money_manual','awaiting_admin','GA');

select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a2'), 0,
  'paiement en attente : rien gagné');
update payments set status='succeeded' where id='c9000000-0000-0000-0000-000000000101';
select is((select status from competition_registrations
            where competition_id='c9000000-0000-0000-0000-00000000c003'
              and player_id='c9000000-0000-0000-0000-0000000000a2'), 'confirmed',
  'paiement validé : inscription confirmée');
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a2'), 2,
  'paiement validé 1000 F : +2 crédits');
update payments set status='succeeded' where id='c9000000-0000-0000-0000-000000000101';
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a2'), 2,
  'idempotent : pas de double gain');
update payments set status='refunded' where id='c9000000-0000-0000-0000-000000000101';
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a2'), 0,
  'paiement remboursé : crédits retirés');

-- Plafond : 5 + 4 plafonné à 6.
update app_config set value='{"initial":5,"cap":6}' where key='free_reward_credits';
update payments set status='succeeded' where id='c9000000-0000-0000-0000-000000000102';
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a3'), 6,
  'plafond : gain limité au plafond');

-- ─── Crédit rendu ────────────────────────────────────────────────────
update competitions set status='cancelled' where id='c9000000-0000-0000-0000-00000000c001';
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a1'), 5,
  'compétition annulée : crédit rendu');

insert into competition_registrations(competition_id,player_id,status) values
  ('c9000000-0000-0000-0000-00000000c005','c9000000-0000-0000-0000-0000000000a4','confirmed');
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a4'), 4,
  'inscription posée par le service : crédit consommé');
update competition_registrations set status='withdrawn'
 where competition_id='c9000000-0000-0000-0000-00000000c005' and player_id='c9000000-0000-0000-0000-0000000000a4';
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a4'), 5,
  'retrait : crédit rendu');
update competition_registrations set status='confirmed'
 where competition_id='c9000000-0000-0000-0000-00000000c005' and player_id='c9000000-0000-0000-0000-0000000000a4';
delete from competition_registrations
 where competition_id='c9000000-0000-0000-0000-00000000c005' and player_id='c9000000-0000-0000-0000-0000000000a4';
select is((select free_reward_credits from profiles where id='c9000000-0000-0000-0000-0000000000a4'), 5,
  'réinscription puis suppression : solde revenu à 5');

-- ─── Réglages super-admin ────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"c9000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok($$select set_free_reward_credit_settings(3, 0)$$, 'super-admin : règle les crédits');
reset role;
select is(get_free_reward_credit_settings(), '{"initial":3,"cap":0}'::jsonb, 'réglages enregistrés');

select * from finish();
rollback;
