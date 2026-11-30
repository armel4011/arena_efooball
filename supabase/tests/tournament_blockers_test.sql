-- ════════════════════════════════════════════════════════════════════
-- pgTAP — blocages de tournoi (20261201120000)
-- ════════════════════════════════════════════════════════════════════
--   * domicile posé quand la cascade remplit le 2e joueur ;
--   * nul sans vainqueur refusé en élimination directe (soumission + verdict),
--     toujours permis en round-robin, y compris sans poule ;
--   * rappels routés vers /match/<id>.
-- Exécuté en superuser ; rollback final.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(13);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('f1000000-0000-0000-0000-0000000000a1'),('f1000000-0000-0000-0000-0000000000a2'),
  ('f1000000-0000-0000-0000-0000000000a3'),('f1000000-0000-0000-0000-0000000000a4');
insert into profiles(id,username,email,country_code,referral_code,role) values
  ('f1000000-0000-0000-0000-0000000000a1','tb_a','tba@ci.invalid','CI','TBKA','player'),
  ('f1000000-0000-0000-0000-0000000000a2','tb_b','tbb@ci.invalid','CI','TBKB','player'),
  ('f1000000-0000-0000-0000-0000000000a3','tb_c','tbc@ci.invalid','CI','TBKC','player'),
  ('f1000000-0000-0000-0000-0000000000a4','tb_d','tbd@ci.invalid','CI','TBKD','player');

-- Bracket 4 joueurs façon générateur admin : aucun home_player_id fourni.
insert into competitions(id,name,game,format,start_date,max_players,registration_fee,registration_currency) values
  ('f1000000-0000-0000-0000-0000000000c1','TBK','efootball','single_elimination',now()+interval '1 day',4,0,'XOF'),
  ('f1000000-0000-0000-0000-0000000000c2','TBR','efootball','round_robin',now()+interval '1 day',4,0,'XOF');
insert into phases(id,competition_id,phase_order,type,status) values
  ('f1000000-0000-0000-0000-0000000000e1','f1000000-0000-0000-0000-0000000000c1',1,'knockout','ongoing'),
  ('f1000000-0000-0000-0000-0000000000e2','f1000000-0000-0000-0000-0000000000c2',1,'round_robin','ongoing');
insert into matches(id,competition_id,phase_id,round,player1_id,player2_id,status) values
  ('f1000000-0000-0000-0000-0000000000d1','f1000000-0000-0000-0000-0000000000c1','f1000000-0000-0000-0000-0000000000e1',1,
   'f1000000-0000-0000-0000-0000000000a1','f1000000-0000-0000-0000-0000000000a2','scheduled'),
  ('f1000000-0000-0000-0000-0000000000d2','f1000000-0000-0000-0000-0000000000c1','f1000000-0000-0000-0000-0000000000e1',1,
   'f1000000-0000-0000-0000-0000000000a3','f1000000-0000-0000-0000-0000000000a4','scheduled');
insert into matches(id,competition_id,phase_id,round,status) values
  ('f1000000-0000-0000-0000-0000000000d3','f1000000-0000-0000-0000-0000000000c1','f1000000-0000-0000-0000-0000000000e1',2,'pending');
insert into bracket_nodes(id,competition_id,phase_id,round_number,position_in_round,total_rounds,match_id,next_node_id,next_position) values
  ('f1000000-0000-0000-0000-0000000000f3','f1000000-0000-0000-0000-0000000000c1','f1000000-0000-0000-0000-0000000000e1',2,1,2,'f1000000-0000-0000-0000-0000000000d3',null,null),
  ('f1000000-0000-0000-0000-0000000000f1','f1000000-0000-0000-0000-0000000000c1','f1000000-0000-0000-0000-0000000000e1',1,1,2,'f1000000-0000-0000-0000-0000000000d1','f1000000-0000-0000-0000-0000000000f3','player1'),
  ('f1000000-0000-0000-0000-0000000000f2','f1000000-0000-0000-0000-0000000000c1','f1000000-0000-0000-0000-0000000000e1',1,2,2,'f1000000-0000-0000-0000-0000000000d2','f1000000-0000-0000-0000-0000000000f3','player2');

-- ─── Domicile ───────────────────────────────────────────────────────
select is((select home_player_id from matches where id='f1000000-0000-0000-0000-0000000000d1'),
  'f1000000-0000-0000-0000-0000000000a1'::uuid, 'insert sans domicile → player1');

update matches set status='completed', score1=2, score2=0,
  winner_id='f1000000-0000-0000-0000-0000000000a1' where id='f1000000-0000-0000-0000-0000000000d1';
select is((select home_player_id from matches where id='f1000000-0000-0000-0000-0000000000d3'),
  null::uuid, 'un seul joueur connu → pas encore de domicile');

update matches set status='completed', score1=0, score2=1,
  winner_id='f1000000-0000-0000-0000-0000000000a4' where id='f1000000-0000-0000-0000-0000000000d2';
select is((select home_player_id from matches where id='f1000000-0000-0000-0000-0000000000d3'),
  'f1000000-0000-0000-0000-0000000000a1'::uuid, 'finale complète → domicile posé par la cascade');

update matches set home_player_id='f1000000-0000-0000-0000-0000000000a4' where id='f1000000-0000-0000-0000-0000000000d3';
select is((select home_player_id from matches where id='f1000000-0000-0000-0000-0000000000d3'),
  'f1000000-0000-0000-0000-0000000000a4'::uuid, 'un domicile valide est conservé');

update matches set home_player_id='f1000000-0000-0000-0000-0000000000a2' where id='f1000000-0000-0000-0000-0000000000d3';
select is((select home_player_id from matches where id='f1000000-0000-0000-0000-0000000000d3'),
  'f1000000-0000-0000-0000-0000000000a1'::uuid, 'un domicile étranger au match est corrigé');

-- ─── Nul en élimination directe ─────────────────────────────────────
select throws_ok(
  $$update matches set status='completed', score1=1, score2=1, winner_id=null
      where id='f1000000-0000-0000-0000-0000000000d3'$$,
  'AR001', null, 'verdict nul refusé en élimination directe');

select throws_ok(
  $$insert into match_events(match_id,type,created_by,payload) values
      ('f1000000-0000-0000-0000-0000000000d3','score_submitted',
       'f1000000-0000-0000-0000-0000000000a1','{"score1":1,"score2":1}')$$,
  'AR001', null, 'soumission nulle sans tirs au but refusée');

select throws_ok(
  $$insert into match_events(match_id,type,created_by,payload) values
      ('f1000000-0000-0000-0000-0000000000d3','score_submitted',
       'f1000000-0000-0000-0000-0000000000a1',
       '{"score1":1,"score2":1,"via_penalties":true,"penalty1":4,"penalty2":4}')$$,
  'AR001', null, 'tirs au but à égalité refusés');

select lives_ok(
  $$insert into match_events(match_id,type,created_by,payload) values
      ('f1000000-0000-0000-0000-0000000000d3','score_submitted',
       'f1000000-0000-0000-0000-0000000000a1',
       '{"score1":1,"score2":1,"via_penalties":true,"penalty1":5,"penalty2":4}')$$,
  'égalité + tirs au but départagés acceptée');

select lives_ok(
  $$update matches set status='cancelled' where id='f1000000-0000-0000-0000-0000000000d3'$$,
  'annuler un match à élimination reste possible');

-- ─── Round-robin sans poule (générateur admin) : nul permis ─────────
insert into matches(id,competition_id,phase_id,round,player1_id,player2_id,status) values
  ('f1000000-0000-0000-0000-0000000000d4','f1000000-0000-0000-0000-0000000000c2','f1000000-0000-0000-0000-0000000000e2',1,
   'f1000000-0000-0000-0000-0000000000a1','f1000000-0000-0000-0000-0000000000a2','scheduled');
select lives_ok(
  $$insert into match_events(match_id,type,created_by,payload) values
      ('f1000000-0000-0000-0000-0000000000d4','score_submitted',
       'f1000000-0000-0000-0000-0000000000a1','{"score1":1,"score2":1}')$$,
  'round-robin sans poule : soumission nulle acceptée');
select lives_ok(
  $$update matches set status='completed', score1=1, score2=1
      where id='f1000000-0000-0000-0000-0000000000d4'$$,
  'round-robin sans poule : verdict nul accepté');

-- ─── Rappels ────────────────────────────────────────────────────────
select is(
  (select count(*)::int from pg_proc
    where pronamespace = 'public'::regnamespace
      and proname in ('_dispatch_match_reminders','notify_match_room_activated')
      and prosrc like '%''/match/''%' and prosrc not like '%/matches/%'),
  2, 'les deux fonctions de rappel visent /match/<id>');

select * from finish();
rollback;
