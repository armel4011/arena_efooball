-- ════════════════════════════════════════════════════════════════════
-- pgTAP — élimination directe : programmation match par match
-- ════════════════════════════════════════════════════════════════════
-- Couvre 20261207120000_knockout_progressive_scheduling :
--   * un match suivant est programmé dès que SES matchs d'origine sont
--     terminés, sans attendre le reste du tour ;
--   * walkover quand un match d'origine est annulé (double absence) ;
--   * un match du tour suivant déjà complet (deux exemptés) est programmé
--     à la première fin de match du tour ;
--   * plafond du générateur SQL relevé à 1 024 joueurs.
--
-- Exécuté en superuser (bypass RLS / guards) ; rollback final.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(14);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('c7000000-0000-0000-0000-0000000000a1'),('c7000000-0000-0000-0000-0000000000a2'),
  ('c7000000-0000-0000-0000-0000000000a3'),('c7000000-0000-0000-0000-0000000000a4'),
  ('c7000000-0000-0000-0000-0000000000a5'),('c7000000-0000-0000-0000-0000000000a6'),
  ('c7000000-0000-0000-0000-0000000000a7'),('c7000000-0000-0000-0000-0000000000a8');
insert into profiles(id,username,email,country_code,referral_code,role) values
  ('c7000000-0000-0000-0000-0000000000a1','kp_a','kpa@ci.invalid','CI','KPSA','player'),
  ('c7000000-0000-0000-0000-0000000000a2','kp_b','kpb@ci.invalid','CI','KPSB','player'),
  ('c7000000-0000-0000-0000-0000000000a3','kp_c','kpc@ci.invalid','CI','KPSC','player'),
  ('c7000000-0000-0000-0000-0000000000a4','kp_d','kpd@ci.invalid','CI','KPSD','player'),
  ('c7000000-0000-0000-0000-0000000000a5','kp_e','kpe@ci.invalid','CI','KPSE','player'),
  ('c7000000-0000-0000-0000-0000000000a6','kp_f','kpf@ci.invalid','CI','KPSF','player'),
  ('c7000000-0000-0000-0000-0000000000a7','kp_g','kpg@ci.invalid','CI','KPSG','player'),
  ('c7000000-0000-0000-0000-0000000000a8','kp_h','kph@ci.invalid','CI','KPSH','player');

-- ════════════════════════════════════════════════════════════════════
-- COMP1 — 8 joueurs : 4 quarts (q1..q4) → 2 demies (s1, s2) → finale (f)
-- ════════════════════════════════════════════════════════════════════
insert into competitions(id,name,game,format,start_date,max_players,registration_fee,registration_currency,match_interval_minutes) values
  ('c7000000-0000-0000-0000-0000000000c1','KPS1','efootball','single_elimination',now()+interval '1 day',8,0,'XOF',10);
insert into phases(id,competition_id,phase_order,type,status) values
  ('c7000000-0000-0000-0000-0000000000e1','c7000000-0000-0000-0000-0000000000c1',1,'knockout','ongoing');

insert into matches(id,competition_id,phase_id,round,player1_id,player2_id,status) values
  ('c7000000-0000-0000-0000-000000000d01','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,
   'c7000000-0000-0000-0000-0000000000a1','c7000000-0000-0000-0000-0000000000a2','scheduled'),
  ('c7000000-0000-0000-0000-000000000d02','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,
   'c7000000-0000-0000-0000-0000000000a3','c7000000-0000-0000-0000-0000000000a4','scheduled'),
  ('c7000000-0000-0000-0000-000000000d03','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,
   'c7000000-0000-0000-0000-0000000000a5','c7000000-0000-0000-0000-0000000000a6','scheduled'),
  ('c7000000-0000-0000-0000-000000000d04','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,
   'c7000000-0000-0000-0000-0000000000a7','c7000000-0000-0000-0000-0000000000a8','scheduled');
insert into matches(id,competition_id,phase_id,round,status) values
  ('c7000000-0000-0000-0000-000000000d05','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',2,'pending'),
  ('c7000000-0000-0000-0000-000000000d06','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',2,'pending'),
  ('c7000000-0000-0000-0000-000000000d07','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',3,'pending');

-- Arbre (bracket_nodes) : finale, demies, puis quarts.
insert into bracket_nodes(id,competition_id,phase_id,round_number,position_in_round,total_rounds,match_id,next_node_id,next_position) values
  ('c7000000-0000-0000-0000-000000000f07','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',3,0,3,'c7000000-0000-0000-0000-000000000d07',null,null),
  ('c7000000-0000-0000-0000-000000000f05','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',2,0,3,'c7000000-0000-0000-0000-000000000d05','c7000000-0000-0000-0000-000000000f07','player1'),
  ('c7000000-0000-0000-0000-000000000f06','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',2,1,3,'c7000000-0000-0000-0000-000000000d06','c7000000-0000-0000-0000-000000000f07','player2'),
  ('c7000000-0000-0000-0000-000000000f01','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,0,3,'c7000000-0000-0000-0000-000000000d01','c7000000-0000-0000-0000-000000000f05','player1'),
  ('c7000000-0000-0000-0000-000000000f02','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,1,3,'c7000000-0000-0000-0000-000000000d02','c7000000-0000-0000-0000-000000000f05','player2'),
  ('c7000000-0000-0000-0000-000000000f03','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,2,3,'c7000000-0000-0000-0000-000000000d03','c7000000-0000-0000-0000-000000000f06','player1'),
  ('c7000000-0000-0000-0000-000000000f04','c7000000-0000-0000-0000-0000000000c1','c7000000-0000-0000-0000-0000000000e1',1,3,3,'c7000000-0000-0000-0000-000000000d04','c7000000-0000-0000-0000-000000000f06','player2');

-- ─── q1 terminé : la demie s1 attend encore q2 ─────────────────────
update matches set status='completed', score1=2, score2=0,
  winner_id='c7000000-0000-0000-0000-0000000000a1'
  where id='c7000000-0000-0000-0000-000000000d01';

select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d05'),
  'pending', 's1 reste pending tant que q2 n''est pas terminé');

-- ─── q2 terminé : s1 programmée SANS attendre q3/q4 ────────────────
update matches set status='completed', score1=0, score2=1,
  winner_id='c7000000-0000-0000-0000-0000000000a4'
  where id='c7000000-0000-0000-0000-000000000d02';

select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d05'),
  'scheduled', 's1 programmée dès la fin de ses deux quarts (q3/q4 encore en cours)');
select ok((select scheduled_at >= now() from matches where id='c7000000-0000-0000-0000-000000000d05'),
  's1 : heure de programmation jamais dans le passé');
select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d06'),
  'pending', 's2 reste pending (ses quarts ne sont pas joués)');
select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d03'),
  'scheduled', 'q3 non touché');

-- ─── q3 annulé (double absence), q4 terminé : walkover pour s2 ─────
update matches set status='cancelled'
  where id='c7000000-0000-0000-0000-000000000d03';

select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d06'),
  'pending', 's2 attend encore q4 après l''annulation de q3');

update matches set status='completed', score1=3, score2=0,
  winner_id='c7000000-0000-0000-0000-0000000000a7'
  where id='c7000000-0000-0000-0000-000000000d04';

select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d06'),
  'completed', 's2 : walkover (un seul qualifié, l''autre quart annulé)');
select is((select winner_id from matches where id='c7000000-0000-0000-0000-000000000d06'),
  'c7000000-0000-0000-0000-0000000000a7'::uuid, 's2 : le gagnant de q4 passe');
select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d07'),
  'pending', 'finale pending tant que s1 n''est pas jouée');

-- ─── s1 terminée : finale programmée ───────────────────────────────
update matches set status='completed', score1=2, score2=1,
  winner_id='c7000000-0000-0000-0000-0000000000a1'
  where id='c7000000-0000-0000-0000-000000000d05';

select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d07'),
  'scheduled', 'finale programmée dès la fin des deux demies');

-- ════════════════════════════════════════════════════════════════════
-- COMP2 — deux exemptés au 1er tour : leur match du 2e tour (x) est
-- complet dès la création ; il est programmé à la 1re fin de match.
-- ════════════════════════════════════════════════════════════════════
insert into competitions(id,name,game,format,start_date,max_players,registration_fee,registration_currency,match_interval_minutes) values
  ('c7000000-0000-0000-0000-0000000000c2','KPS2','efootball','single_elimination',now()+interval '1 day',8,0,'XOF',10);
insert into phases(id,competition_id,phase_order,type,status) values
  ('c7000000-0000-0000-0000-0000000000e2','c7000000-0000-0000-0000-0000000000c2',1,'knockout','ongoing');

insert into matches(id,competition_id,phase_id,round,player1_id,player2_id,status) values
  -- x : 2e tour, déjà rempli par deux exemptés
  ('c7000000-0000-0000-0000-000000000d11','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',2,
   'c7000000-0000-0000-0000-0000000000a1','c7000000-0000-0000-0000-0000000000a2','pending'),
  -- y : 2e tour, alimenté par r3/r4
  ('c7000000-0000-0000-0000-000000000d12','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',2,
   null,null,'pending'),
  -- r3 / r4 : vrais matchs du 1er tour
  ('c7000000-0000-0000-0000-000000000d13','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',1,
   'c7000000-0000-0000-0000-0000000000a3','c7000000-0000-0000-0000-0000000000a4','scheduled'),
  ('c7000000-0000-0000-0000-000000000d14','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',1,
   'c7000000-0000-0000-0000-0000000000a5','c7000000-0000-0000-0000-0000000000a6','scheduled');
insert into bracket_nodes(id,competition_id,phase_id,round_number,position_in_round,total_rounds,match_id,next_node_id,next_position) values
  ('c7000000-0000-0000-0000-000000000f11','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',2,0,2,'c7000000-0000-0000-0000-000000000d11',null,null),
  ('c7000000-0000-0000-0000-000000000f12','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',2,1,2,'c7000000-0000-0000-0000-000000000d12',null,null),
  ('c7000000-0000-0000-0000-000000000f13','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',1,2,2,'c7000000-0000-0000-0000-000000000d13','c7000000-0000-0000-0000-000000000f12','player1'),
  ('c7000000-0000-0000-0000-000000000f14','c7000000-0000-0000-0000-0000000000c2','c7000000-0000-0000-0000-0000000000e2',1,3,2,'c7000000-0000-0000-0000-000000000d14','c7000000-0000-0000-0000-000000000f12','player2');

update matches set status='completed', score1=1, score2=0,
  winner_id='c7000000-0000-0000-0000-0000000000a3'
  where id='c7000000-0000-0000-0000-000000000d13';

select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d11'),
  'scheduled', 'match de deux exemptés programmé à la 1re fin de match du tour');
select ok((select m.scheduled_at >= c.start_date + interval '10 minutes'
             from matches m join competitions c on c.id = m.competition_id
            where m.id='c7000000-0000-0000-0000-000000000d11'),
  'jamais programmé avant le début de la compétition');
select is((select status::text from matches where id='c7000000-0000-0000-0000-000000000d12'),
  'pending', 'y attend encore r4');

-- ─── Plafond du générateur SQL ─────────────────────────────────────
select ok(position('v_player_count > 1024' in
            pg_get_functiondef('public.generate_single_elim_bracket(uuid)'::regprocedure)) > 0,
  'élimination directe : plafond relevé à 1 024 joueurs');

select * from finish();
rollback;
