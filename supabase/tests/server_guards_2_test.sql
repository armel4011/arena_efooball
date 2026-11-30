-- ════════════════════════════════════════════════════════════════════
-- pgTAP — gardes serveur, suite (20261201140000)
-- ════════════════════════════════════════════════════════════════════
-- Chaque refus a son pendant : le flux légitime correspondant doit passer.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(43);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('b8000000-0000-0000-0000-0000000000a1'),('b8000000-0000-0000-0000-0000000000a2'),
  ('b8000000-0000-0000-0000-0000000000a3'),('b8000000-0000-0000-0000-0000000000a4'),
  ('b8000000-0000-0000-0000-0000000000b1'),('b8000000-0000-0000-0000-0000000000b2'),
  ('b8000000-0000-0000-0000-0000000000b3');
insert into profiles(id,username,email,country_code,referral_code,role,totp_secret,fcm_token) values
  ('b8000000-0000-0000-0000-0000000000a1','s2_a','s2a@ci.invalid','GA','S2A1','player',null,null),
  ('b8000000-0000-0000-0000-0000000000a2','s2_b','s2b@ci.invalid','GA','S2B1','player',null,null),
  ('b8000000-0000-0000-0000-0000000000a3','s2_c','s2c@ci.invalid','GA','S2C1','player',null,null),
  ('b8000000-0000-0000-0000-0000000000a4','s2_d','s2d@ci.invalid','GA','S2D1','player',null,null),
  ('b8000000-0000-0000-0000-0000000000b1','s2_admin','s2e@ci.invalid','GA','S2E1','admin',null,null),
  ('b8000000-0000-0000-0000-0000000000b2','s2_super','s2f@ci.invalid','GA','S2F1','super_admin','SECRET','TOKEN'),
  ('b8000000-0000-0000-0000-0000000000b3','s2_coll','s2g@ci.invalid','GA','S2G1','collector',null,null);

-- c1 gratuite ouverte 2 places · c2 gratuite terminée · c3 payante · c4 à prix
-- en cours (bracket 4) · c5 à prix terminée.
insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution) values
  ('b8000000-0000-0000-0000-00000000c001','F','efootball','single_elimination','registration_open',now()+interval '1 day',2,0,'XAF','GA',false,0,'[]'),
  ('b8000000-0000-0000-0000-00000000c002','FT','efootball','single_elimination','completed',now(),8,0,'XAF','GA',false,0,'[]'),
  ('b8000000-0000-0000-0000-00000000c003','P','efootball','single_elimination','registration_open',now()+interval '1 day',8,1000,'XAF','GA',false,0,'[]'),
  ('b8000000-0000-0000-0000-00000000c004','K','efootball','single_elimination','ongoing',now(),4,0,'XAF','GA',false,10000,'[7000,3000]'),
  ('b8000000-0000-0000-0000-00000000c005','PT','efootball','single_elimination','completed',now(),8,0,'XAF','GA',false,10000,'[7000,3000]');
insert into competition_registrations(competition_id,player_id,status,final_rank) values
  ('b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000a1','confirmed',null),
  ('b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000a2','confirmed',null),
  ('b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000a3','confirmed',null),
  ('b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000a4','confirmed',null),
  ('b8000000-0000-0000-0000-00000000c005','b8000000-0000-0000-0000-0000000000a1','confirmed',1);

insert into phases(id,competition_id,phase_order,type,status) values
  ('b8000000-0000-0000-0000-0000000000e1','b8000000-0000-0000-0000-00000000c004',1,'knockout','ongoing');
insert into matches(id,competition_id,phase_id,round,player1_id,player2_id,status,scheduled_at) values
  ('b8000000-0000-0000-0000-0000000000d1','b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000e1',1,'b8000000-0000-0000-0000-0000000000a1','b8000000-0000-0000-0000-0000000000a2','scheduled',now()),
  ('b8000000-0000-0000-0000-0000000000d2','b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000e1',1,'b8000000-0000-0000-0000-0000000000a3','b8000000-0000-0000-0000-0000000000a4','scheduled',now()),
  ('b8000000-0000-0000-0000-0000000000d3','b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000e1',2,null,null,'pending',null),
  ('b8000000-0000-0000-0000-0000000000d4','b8000000-0000-0000-0000-00000000c005',null,1,'b8000000-0000-0000-0000-0000000000a1','b8000000-0000-0000-0000-0000000000a2','scheduled',now()),
  ('b8000000-0000-0000-0000-0000000000d5','b8000000-0000-0000-0000-00000000c005',null,1,'b8000000-0000-0000-0000-0000000000a1','b8000000-0000-0000-0000-0000000000a2','completed',now());
update matches set winner_id='b8000000-0000-0000-0000-0000000000a1' where id='b8000000-0000-0000-0000-0000000000d5';
insert into bracket_nodes(id,competition_id,phase_id,round_number,position_in_round,total_rounds,match_id,next_node_id,next_position) values
  ('b8000000-0000-0000-0000-0000000000f3','b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000e1',2,1,2,'b8000000-0000-0000-0000-0000000000d3',null,null),
  ('b8000000-0000-0000-0000-0000000000f1','b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000e1',1,1,2,'b8000000-0000-0000-0000-0000000000d1','b8000000-0000-0000-0000-0000000000f3','player1'),
  ('b8000000-0000-0000-0000-0000000000f2','b8000000-0000-0000-0000-00000000c004','b8000000-0000-0000-0000-0000000000e1',1,2,2,'b8000000-0000-0000-0000-0000000000d2','b8000000-0000-0000-0000-0000000000f3','player2');

insert into payment_collectors(id,profile_id,country_code,quota_local) values
  ('b8000000-0000-0000-0000-0000000000c1','b8000000-0000-0000-0000-0000000000b3','GA',5000);
insert into payments(id,user_id,competition_id,amount_local,currency,provider,status,country_code,collector_id) values
  ('b8000000-0000-0000-0000-000000000101','b8000000-0000-0000-0000-0000000000a1','b8000000-0000-0000-0000-00000000c003',1000,'XAF','mobile_money_manual','awaiting_admin','GA','b8000000-0000-0000-0000-0000000000c1'),
  ('b8000000-0000-0000-0000-000000000102','b8000000-0000-0000-0000-0000000000a2','b8000000-0000-0000-0000-00000000c003',1000,'XAF','mobile_money_manual','awaiting_admin','GA','b8000000-0000-0000-0000-0000000000c1'),
  ('b8000000-0000-0000-0000-000000000103','b8000000-0000-0000-0000-0000000000a3','b8000000-0000-0000-0000-00000000c003',1000,'XAF','mobile_money_manual','awaiting_admin','GA','b8000000-0000-0000-0000-0000000000c1');

-- ─── 1. Collecteur ──────────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000b3","role":"authenticated"}';
select lives_ok($$select collector_validate_payment('b8000000-0000-0000-0000-000000000101')$$,'collecteur : valide un paiement');
reset role;
select is((select outstanding_local::int from payment_collectors where id='b8000000-0000-0000-0000-0000000000c1'),1000,'encours compté une seule fois');
select is((select count(*)::int from competition_registrations where competition_id='b8000000-0000-0000-0000-00000000c003'),1,'paiement validé → inscrit (trigger non bloqué)');

set local role authenticated;
select lives_ok($$select declare_collector_remittance('b8000000-0000-0000-0000-0000000000c1',null)$$,'collecteur : déclare 1000');
select lives_ok($$select collector_validate_payment('b8000000-0000-0000-0000-000000000102')$$,'collecteur : encaisse 1000 de plus après la déclaration');

set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok($$update payments set status='succeeded' where id='b8000000-0000-0000-0000-000000000103'$$,'super-admin : valide un paiement collecteur');
reset role;
select is((select outstanding_local::int from payment_collectors where id='b8000000-0000-0000-0000-0000000000c1'),3000,'validation super-admin due par le collecteur');
set local role authenticated;
select lives_ok($$select validate_collector_remittance((select id from collector_remittances where collector_id='b8000000-0000-0000-0000-0000000000c1'))$$,'super-admin : valide le versement');
reset role;
select is((select outstanding_local::int from payment_collectors where id='b8000000-0000-0000-0000-0000000000c1'),2000,'seul le montant déclaré est déduit');
insert into collector_remittances(collector_id,amount_local) values ('b8000000-0000-0000-0000-0000000000c1',10);
select throws_ok($$insert into collector_remittances(collector_id,amount_local) values ('b8000000-0000-0000-0000-0000000000c1',20)$$,'23505',null,'une seule déclaration en attente');

-- ─── 2. Inscriptions ────────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok($$insert into competition_registrations(competition_id,player_id,status,final_rank) values ('b8000000-0000-0000-0000-00000000c001','b8000000-0000-0000-0000-0000000000a1','confirmed',1)$$,'inscription gratuite : acceptée');
select is((select final_rank from competition_registrations where competition_id='b8000000-0000-0000-0000-00000000c001' and player_id='b8000000-0000-0000-0000-0000000000a1'),null::int,'rang fourni par le client ignoré');
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000a2","role":"authenticated"}';
select throws_ok($$insert into competition_registrations(competition_id,player_id,status) values ('b8000000-0000-0000-0000-00000000c002','b8000000-0000-0000-0000-0000000000a2','confirmed')$$,'42501',null,'compétition terminée : refusée');
select throws_ok($$insert into competition_registrations(competition_id,player_id,status) values ('b8000000-0000-0000-0000-00000000c003','b8000000-0000-0000-0000-0000000000a4','confirmed')$$,'42501',null,'inscrire quelqu''un d''autre : refusée');
select lives_ok($$insert into competition_registrations(competition_id,player_id,status) values ('b8000000-0000-0000-0000-00000000c001','b8000000-0000-0000-0000-0000000000a2','confirmed')$$,'dernière place : acceptée');
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000a3","role":"authenticated"}';
select throws_ok($$insert into competition_registrations(competition_id,player_id,status) values ('b8000000-0000-0000-0000-00000000c001','b8000000-0000-0000-0000-0000000000a3','confirmed')$$,'42501',null,'compétition complète : refusée');
select is(_registration_refusal('b8000000-0000-0000-0000-00000000c003','b8000000-0000-0000-0000-0000000000a1'),'compte inactif','l''aide ne renseigne pas sur autrui');
reset role;
update profiles set is_active=false where id='b8000000-0000-0000-0000-0000000000a4';
update competitions set registration_fee=0 where id='b8000000-0000-0000-0000-00000000c003';
set local role authenticated;
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000a4","role":"authenticated"}';
select throws_ok($$insert into competition_registrations(competition_id,player_id,status) values ('b8000000-0000-0000-0000-00000000c003','b8000000-0000-0000-0000-0000000000a4','confirmed')$$,'42501',null,'compte banni : refusée');

-- ─── 3. Admin simple ────────────────────────────────────────────────
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000b1","role":"authenticated"}';
select throws_ok($$insert into competition_registrations(competition_id,player_id,status,final_rank) values ('b8000000-0000-0000-0000-00000000c005','b8000000-0000-0000-0000-0000000000a2','confirmed',1)$$,'42501',null,'admin : insertion d''un classé refusée');
select lives_ok($$delete from competition_registrations where competition_id='b8000000-0000-0000-0000-00000000c005'$$,'admin : suppression d''inscription sans erreur…');
select is((select count(*)::int from competition_registrations where competition_id='b8000000-0000-0000-0000-00000000c005'),1,'…mais sans effet');
select throws_ok($$update competition_registrations set player_id='b8000000-0000-0000-0000-0000000000a2' where competition_id='b8000000-0000-0000-0000-00000000c005'$$,'42501',null,'admin : changer le joueur classé refusé');
select lives_ok($$update competition_registrations set final_rank=2 where competition_id='b8000000-0000-0000-0000-00000000c001' and player_id='b8000000-0000-0000-0000-0000000000a1'$$,'admin : rang sans cagnotte reste possible');
select throws_ok($$insert into matches(competition_id,round,player1_id,player2_id,status,winner_id) values ('b8000000-0000-0000-0000-00000000c005',1,'b8000000-0000-0000-0000-0000000000a1','b8000000-0000-0000-0000-0000000000a2','completed','b8000000-0000-0000-0000-0000000000a2')$$,'42501',null,'admin : match déjà gagné refusé');
select lives_ok($$insert into matches(competition_id,round,player1_id,player2_id,status) values ('b8000000-0000-0000-0000-00000000c005',1,'b8000000-0000-0000-0000-0000000000a1','b8000000-0000-0000-0000-0000000000a2','pending')$$,'admin : générer un match reste possible');
select throws_ok($$delete from matches where id='b8000000-0000-0000-0000-0000000000d5'$$,'42501',null,'admin : supprimer un match joué refusé');
select throws_ok($$update matches set player2_id='b8000000-0000-0000-0000-0000000000a3' where id='b8000000-0000-0000-0000-0000000000d4'$$,'42501',null,'admin : changer l''appariement refusé');
select lives_ok($$update matches set scheduled_at=now()+interval '1 hour' where id='b8000000-0000-0000-0000-0000000000d4'$$,'admin : replanifier reste possible');
select is((select count(*)::int from admin_filter_users(p_search := 's2_super') where totp_secret is not null or fcm_token is not null),0,'liste admin : ni secret ni jeton');
select is((select username from admin_filter_users(p_search := 's2_super')),'s2_super','liste admin : le reste est renvoyé');
reset role;

-- ─── 4. Classement ──────────────────────────────────────────────────
update matches set status='completed', score1=1, score2=0, winner_id='b8000000-0000-0000-0000-0000000000a1' where id='b8000000-0000-0000-0000-0000000000d1';
update matches set status='completed', score1=1, score2=0, winner_id='b8000000-0000-0000-0000-0000000000a3' where id='b8000000-0000-0000-0000-0000000000d2';
update matches set status='cancelled' where id='b8000000-0000-0000-0000-0000000000d3';
select is((select status::text from competitions where id='b8000000-0000-0000-0000-00000000c004'),'ongoing','finale annulée → compétition non clôturée');
select throws_ok($$insert into payouts(user_id,competition_id,amount_local,currency,status) values ('b8000000-0000-0000-0000-0000000000a2','b8000000-0000-0000-0000-00000000c004',7000,'XAF','pending_admin_validation')$$,'23514',null,'versement sans champion refusé');
update matches set status='completed', score1=0, score2=1, winner_id='b8000000-0000-0000-0000-0000000000a3' where id='b8000000-0000-0000-0000-0000000000d3';
select is((select status::text from competitions where id='b8000000-0000-0000-0000-00000000c004'),'completed','vainqueur désigné → clôturée');
select is((select string_agg(player_id::text, ',' order by final_rank) from competition_registrations where competition_id='b8000000-0000-0000-0000-00000000c004' and final_rank<=2),
  'b8000000-0000-0000-0000-0000000000a3,b8000000-0000-0000-0000-0000000000a1','champion puis finaliste');
update matches set winner_id='b8000000-0000-0000-0000-0000000000a1', score1=2 where id='b8000000-0000-0000-0000-0000000000d3';
select lives_ok($$select compute_competition_final_ranks('b8000000-0000-0000-0000-00000000c004')$$,'permutation de rangs sans collision');
select is((select player_id from competition_registrations where competition_id='b8000000-0000-0000-0000-00000000c004' and final_rank=1),'b8000000-0000-0000-0000-0000000000a1'::uuid,'nouveau champion au rang 1');

-- ─── 5. Preuves ─────────────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"b8000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select lives_ok($$insert into streams(id,match_id,player_id,is_public,is_active,ended_at,storage_path,expires_at,proof_committed_at,proof_hash_verified,capture_status) values
  ('b8000000-0000-0000-0000-0000000000f9','b8000000-0000-0000-0000-0000000000d4','b8000000-0000-0000-0000-0000000000a1',false,true,now()-interval '9 days','x/y/z',now()-interval '1 day',now(),true,'committed')$$,'session ouverte');
reset role;
select ok((select ended_at is null and storage_path is null and expires_at is null and proof_committed_at is null and proof_hash_verified is null and capture_status is null from streams where id='b8000000-0000-0000-0000-0000000000f9'),'champs de preuve neutralisés');
set local role authenticated;
select throws_ok($$update streams set storage_path='autre/joueur.mp4', expires_at=now()-interval '1 day' where id='b8000000-0000-0000-0000-0000000000f9'$$,'42501',null,'chemin de preuve figé');
select throws_ok($$update streams set url='https://exemple.invalid' where id='b8000000-0000-0000-0000-0000000000f9'$$,'42501',null,'lien externe refusé');
select lives_ok($$update streams set url='b8000000-0000-0000-0000-0000000000d4/b8000000-0000-0000-0000-0000000000a1/1.mp4' where id='b8000000-0000-0000-0000-0000000000f9'$$,'son fichier : accepté');
select lives_ok($$update streams set is_active=false, ended_at=now()-interval '9 days' where id='b8000000-0000-0000-0000-0000000000f9'$$,'clôture de session : acceptée');
select ok((select ended_at > now()-interval '1 minute' from streams where id='b8000000-0000-0000-0000-0000000000f9'),'date de fin = serveur');

select * from finish();
rollback;
