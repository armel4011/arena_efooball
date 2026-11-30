-- ════════════════════════════════════════════════════════════════════
-- pgTAP — gardes serveur (20261201130000)
-- ════════════════════════════════════════════════════════════════════
-- Chaque refus a son pendant : le flux légitime correspondant doit passer.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(35);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('a9000000-0000-0000-0000-0000000000a1'),('a9000000-0000-0000-0000-0000000000a2'),
  ('a9000000-0000-0000-0000-0000000000b1'),('a9000000-0000-0000-0000-0000000000b2'),
  ('a9000000-0000-0000-0000-0000000000b3'),('a9000000-0000-0000-0000-0000000000b4');
insert into profiles(id,username,email,country_code,referral_code,role) values
  ('a9000000-0000-0000-0000-0000000000a1','sg_a','sga@ci.invalid','CM','SGA1','player'),
  ('a9000000-0000-0000-0000-0000000000a2','sg_b','sgb@ci.invalid','CM','SGB1','player'),
  ('a9000000-0000-0000-0000-0000000000b1','sg_admin','sgc@ci.invalid','CM','SGC1','admin'),
  ('a9000000-0000-0000-0000-0000000000b2','sg_super','sgd@ci.invalid','CM','SGD1','super_admin');

insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code) values
  ('a9000000-0000-0000-0000-00000000c001','SG','efootball','single_elimination','ongoing',now(),4,0,'XAF','CM'),
  ('a9000000-0000-0000-0000-00000000c002','SGD','draughts','single_elimination','ongoing',now(),4,0,'XAF','CM');
-- d1 jouable, d2 plus tard, d3 terminé, d4 en litige, d5 dames en cours, d6 dames.
insert into matches(id,competition_id,round,player1_id,player2_id,status,scheduled_at,winner_id) values
  ('a9000000-0000-0000-0000-0000000000d1','a9000000-0000-0000-0000-00000000c001',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','scheduled',now(),null),
  ('a9000000-0000-0000-0000-0000000000d2','a9000000-0000-0000-0000-00000000c001',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','scheduled',now()+interval '2 hours',null),
  ('a9000000-0000-0000-0000-0000000000d3','a9000000-0000-0000-0000-00000000c001',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','completed',now(),'a9000000-0000-0000-0000-0000000000a1'),
  ('a9000000-0000-0000-0000-0000000000d4','a9000000-0000-0000-0000-00000000c001',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','disputed',now(),null),
  ('a9000000-0000-0000-0000-0000000000d5','a9000000-0000-0000-0000-00000000c002',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','in_progress',now(),null),
  ('a9000000-0000-0000-0000-0000000000d6','a9000000-0000-0000-0000-00000000c002',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','scheduled',now(),null);

-- ─── Joueur EXTÉRIEUR (a2) ──────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"a9000000-0000-0000-0000-0000000000a2","role":"authenticated"}';

select throws_ok($$update matches set scheduled_at=now()-interval '2 hours' where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'horaire figé');
select throws_ok($$update matches set home_player_id='a9000000-0000-0000-0000-0000000000a2' where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'domicile figé');
select throws_ok($$update matches set replayed_at=now() where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'replayed_at figé');
select throws_ok($$update matches set is_streamed=true where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'colonne non listée figée');
select throws_ok($$update matches set status='cancelled' where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'annulation refusée');
select throws_ok($$update matches set status='in_progress' where id='a9000000-0000-0000-0000-0000000000d2'$$,'42501',null,'démarrage 2 h avant refusé');
select throws_ok($$update matches set status='in_progress' where id='a9000000-0000-0000-0000-0000000000d3'$$,'42501',null,'réouverture d''un match terminé refusée');
select throws_ok($$update matches set status='scheduled' where id='a9000000-0000-0000-0000-0000000000d4'$$,'42501',null,'sortie de litige refusée');
select throws_ok($$update matches set player1_ready=true where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'présence adverse refusée');
select throws_ok($$update matches set room_code='FAKE' where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'code par l''extérieur refusé');
select throws_ok($$update matches set player1_team_name='X' where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'équipe adverse refusée');

select lives_ok($$update matches set player2_ready=true where id='a9000000-0000-0000-0000-0000000000d1'$$,'sa présence : acceptée');
select throws_ok($$update matches set player2_ready=false where id='a9000000-0000-0000-0000-0000000000d1'$$,'42501',null,'présence non retirable');
select lives_ok($$update matches set player2_team_name='Lions' where id='a9000000-0000-0000-0000-0000000000d1'$$,'son équipe : acceptée');

-- ─── Joueur DOMICILE (a1) ───────────────────────────────────────────
set local request.jwt.claims = '{"sub":"a9000000-0000-0000-0000-0000000000a1","role":"authenticated"}';

select lives_ok($$update matches set status='in_progress', started_at=now()-interval '3 hours' where id='a9000000-0000-0000-0000-0000000000d1'$$,'démarrage à l''heure : accepté');
select ok((select started_at > now()-interval '1 minute' from matches where id='a9000000-0000-0000-0000-0000000000d1'),'heure de départ = serveur');
select lives_ok($$update matches set status='in_progress', started_at=now()-interval '3 hours' where id='a9000000-0000-0000-0000-0000000000d1'$$,'retry du client : accepté');
select ok((select started_at > now()-interval '1 minute' from matches where id='a9000000-0000-0000-0000-0000000000d1'),'retry : heure inchangée');
select lives_ok($$update matches set room_code='ABC123' where id='a9000000-0000-0000-0000-0000000000d1'$$,'code par le domicile : accepté');

-- ─── Profils : joueur ───────────────────────────────────────────────
set local request.jwt.claims = '{"sub":"a9000000-0000-0000-0000-0000000000b3","role":"authenticated"}';
select lives_ok($$insert into profiles(id,username,email,country_code,referral_code,role,kyc_status,stats) values
  ('a9000000-0000-0000-0000-0000000000b3','sg_new','sge@ci.invalid','CM','SGE1','player','verified','{"wins":99}')$$,'inscription joueur : acceptée');
reset role;
select is((select kyc_status||'/'||(stats->>'wins') from profiles where id='a9000000-0000-0000-0000-0000000000b3'),'none/0','champs d''autorité neutralisés à l''inscription');

-- ─── Profils : admin simple ─────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"a9000000-0000-0000-0000-0000000000b1","role":"authenticated"}';
select throws_ok($$insert into profiles(id,username,email,country_code,referral_code,role) values
  ('a9000000-0000-0000-0000-0000000000b4','sg_evil','sgf@ci.invalid','CM','SGF1','super_admin')$$,'42501',null,'admin : création super_admin refusée');
select throws_ok($$update profiles set is_active=false where id='a9000000-0000-0000-0000-0000000000b2'$$,'42501',null,'admin : super-admin non désactivable');
select throws_ok($$update profiles set id='a9000000-0000-0000-0000-0000000000b4' where id='a9000000-0000-0000-0000-0000000000a2'$$,'42501',null,'admin : identifiant figé');
select lives_ok($$update profiles set is_active=false where id='a9000000-0000-0000-0000-0000000000b3'$$,'admin : bannir un joueur reste possible');
select lives_ok($$delete from profiles where id='a9000000-0000-0000-0000-0000000000b2'$$,'admin : suppression sans erreur…');
select lives_ok($$update matches set scheduled_at=now()+interval '1 hour' where id='a9000000-0000-0000-0000-0000000000d2'$$,'admin : replanifier reste possible');
reset role;
select is((select count(*)::int from profiles where id='a9000000-0000-0000-0000-0000000000b2'),1,'…mais le super-admin est toujours là');

set local role authenticated;
set local request.jwt.claims = '{"sub":"a9000000-0000-0000-0000-0000000000b2","role":"authenticated"}';
select lives_ok($$update profiles set is_active=false where id='a9000000-0000-0000-0000-0000000000b1'$$,'super-admin : gérer un admin reste possible');
reset role;

-- ─── Dames (service_role = Edge Function) ───────────────────────────
set local role service_role;
select throws_ok($$insert into draughts_games(match_id,game_number,white_id,black_id,board_fen) values
  ('a9000000-0000-0000-0000-0000000000d1',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','W:W31:B1')$$,'42501',null,'dames sur un match eFootball refusées');
select throws_ok($$insert into draughts_games(match_id,game_number,white_id,black_id,board_fen) values
  ('a9000000-0000-0000-0000-0000000000d6',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','W:W31:B1')$$,'42501',null,'dames avant le démarrage refusées');
select lives_ok($$insert into draughts_games(match_id,game_number,white_id,black_id,board_fen) values
  ('a9000000-0000-0000-0000-0000000000d5',1,'a9000000-0000-0000-0000-0000000000a1','a9000000-0000-0000-0000-0000000000a2','W:W31:B1')$$,'dames sur un match de dames en cours : acceptées');
select lives_ok($$update matches set status='completed', winner_id='a9000000-0000-0000-0000-0000000000a1', score1=1, score2=0 where id='a9000000-0000-0000-0000-0000000000d5'$$,'fin de partie : acceptée');
select throws_ok($$update matches set winner_id='a9000000-0000-0000-0000-0000000000a2', score1=0, score2=1 where id='a9000000-0000-0000-0000-0000000000d5'$$,'42501',null,'résultat acquis non réécrit');
reset role;
select is((select status from draughts_games where match_id='a9000000-0000-0000-0000-0000000000d5'),'aborted','partie active fermée avec le match');

select * from finish();
rollback;
