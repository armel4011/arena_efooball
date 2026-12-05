-- ════════════════════════════════════════════════════════════════════
-- pgTAP — Réclamation des lots physiques (migration 20261206090000)
-- ════════════════════════════════════════════════════════════════════
--   * generate_payouts crée une réclamation par rang « lot », sans la
--     valeur estimée, de façon idempotente ;
--   * le gagnant choisit l'argent (si permis) ou donne une adresse ;
--   * RLS : le joueur ne voit que ses lots, l'admin ceux de son pays ;
--   * actions admin (expédié, livré, prolonger, annuler) + périmètre pays ;
--   * échéances : rappel puis expiration.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(28);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('9e000000-0000-0000-0000-0000000000a0'),  -- super-admin
  ('9e000000-0000-0000-0000-0000000000c0'),  -- admin CM
  ('9e000000-0000-0000-0000-0000000000c1'),  -- admin CI
  ('9e000000-0000-0000-0000-0000000000b1'),  -- joueur rang 1
  ('9e000000-0000-0000-0000-0000000000b2'),  -- joueur rang 2
  ('9e000000-0000-0000-0000-0000000000b3');  -- joueur rang 3
insert into profiles(id,username,email,country_code,referral_code,role,is_active,permanent_ban,admin_allowed_countries) values
  ('9e000000-0000-0000-0000-0000000000a0','gc_sa','gcsa@ci.invalid','CM','GCSA','super_admin',true,false,null),
  ('9e000000-0000-0000-0000-0000000000c0','gc_cm','gccm@ci.invalid','CM','GCCM','admin',true,false,array['CM']),
  ('9e000000-0000-0000-0000-0000000000c1','gc_ci','gcci@ci.invalid','CI','GCCI','admin',true,false,array['CI']),
  ('9e000000-0000-0000-0000-0000000000b1','gc_p1','gcp1@ci.invalid','CM','GCP1','player',true,false,null),
  ('9e000000-0000-0000-0000-0000000000b2','gc_p2','gcp2@ci.invalid','CM','GCP2','player',true,false,null),
  ('9e000000-0000-0000-0000-0000000000b3','gc_p3','gcp3@ci.invalid','CM','GCP3','player',true,false,null);

-- 1er = console (argent permis), 2e = 20 000, 3e = maillot (pas d'argent).
insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution,prize_gifts) values
  ('9e000000-0000-0000-0000-0000000000d1','Lots','efootball','single_elimination','completed',now()-interval '1 day',4,1000,'XAF','CM',false,20000,'[0,20000,0]',
   '[{"rank":1,"title":"Console de jeu","estimated_value":300000,"cash_alternative":150000},
     {"rank":3,"title":"Maillot officiel","estimated_value":30000}]');
insert into competition_registrations(competition_id,player_id,status,final_rank) values
  ('9e000000-0000-0000-0000-0000000000d1','9e000000-0000-0000-0000-0000000000b1','confirmed',1),
  ('9e000000-0000-0000-0000-0000000000d1','9e000000-0000-0000-0000-0000000000b2','confirmed',2),
  ('9e000000-0000-0000-0000-0000000000d1','9e000000-0000-0000-0000-0000000000b3','confirmed',3);

create temp table _ids(k text primary key, id uuid) on commit drop;
grant all on _ids to authenticated;

-- ─── (1)-(5) génération ─────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000a0"}';
select is(public.generate_payouts('9e000000-0000-0000-0000-0000000000d1'), 3,
  '1 versement + 2 réclamations de lot');
select is(public.generate_payouts('9e000000-0000-0000-0000-0000000000d1'), 0,
  'idempotent : rien de plus au 2e appel');
reset role;

insert into _ids select 'r1', id from gift_claims
  where competition_id='9e000000-0000-0000-0000-0000000000d1' and rank=1;
insert into _ids select 'r3', id from gift_claims
  where competition_id='9e000000-0000-0000-0000-0000000000d1' and rank=3;

select is((select count(*)::int from gift_claims
            where competition_id='9e000000-0000-0000-0000-0000000000d1'), 2,
  'deux réclamations créées');
select ok(not exists (select 1 from gift_claims where gift ? 'estimated_value'),
  'la valeur estimée n''est jamais copiée dans la réclamation');
select is((select count(*)::int from notifications
            where type='gift_won' and user_id in
              ('9e000000-0000-0000-0000-0000000000b1','9e000000-0000-0000-0000-0000000000b3')), 2,
  'chaque gagnant de lot est notifié');

-- ─── (6)-(8) RLS lecture ────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b1"}';
select is((select count(*)::int from gift_claims), 1, 'le joueur ne voit que son lot');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000c0"}';
select is((select count(*)::int from gift_claims), 2, 'l''admin du pays voit les lots');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000c1"}';
select is((select count(*)::int from gift_claims), 0, 'un admin d''un autre pays ne voit rien');

-- ─── (9)-(10) écritures directes interdites ─────────────────────────
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b1"}';
select throws_ok($$ update public.gift_claims set status='delivered' $$,
  '42501', null, 'le joueur ne peut pas modifier sa réclamation directement');
select throws_ok($$
  insert into public.gift_claims(competition_id,user_id,rank,gift,currency,country_code,deadline_at)
  values ('9e000000-0000-0000-0000-0000000000d1','9e000000-0000-0000-0000-0000000000b1',4,
          '{"title":"Faux"}','XAF','CM',now()+interval '1 day') $$,
  '42501', null, 'le joueur ne peut pas créer de réclamation');

-- ─── (11)-(13) argent ───────────────────────────────────────────────
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b3"}';
select throws_ok(format('select public.gift_claim_choose_cash(%L)', (select id from _ids where k='r3')),
  '42501', null, 'argent refusé quand l''admin ne l''a pas permis');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b2"}';
select throws_ok(format('select public.gift_claim_choose_cash(%L)', (select id from _ids where k='r1')),
  'P0002', null, 'un autre joueur ne peut pas réclamer ce lot');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b1"}';
select isnt(public.gift_claim_choose_cash((select id from _ids where k='r1')), null,
  'le gagnant prend l''équivalent en argent');
reset role;

select is((select status from gift_claims where id=(select id from _ids where k='r1')),
  'cash_chosen', 'la réclamation passe en « argent choisi »');
select is((select amount_local from payouts
            where competition_id='9e000000-0000-0000-0000-0000000000d1' and rank=1),
  150000::numeric, 'un versement de l''équivalent argent est créé');

-- ─── (16)-(19) adresse ──────────────────────────────────────────────
set local role authenticated;
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b1"}';
select throws_ok(format($$select public.gift_claim_submit_address(%L,'Paul','699000000','Douala','Rue 12, Akwa')$$,
    (select id from _ids where k='r1')),
  '42501', null, 'plus d''adresse après avoir choisi l''argent');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b3"}';
select throws_ok(format($$select public.gift_claim_submit_address(%L,'Paul','abc','Douala','Rue 12, Akwa')$$,
    (select id from _ids where k='r3')),
  '22023', null, 'téléphone invalide refusé');
select throws_ok(format($$select public.gift_claim_submit_address(%L,'Paul','699000000','Douala','Rue')$$,
    (select id from _ids where k='r3')),
  '22023', null, 'adresse trop courte refusée');
select lives_ok(format($$select public.gift_claim_submit_address(%L,'Paul Mbarga','+237 699 00 00 00','Douala','Rue 12, Akwa','Près de la pharmacie')$$,
    (select id from _ids where k='r3')),
  'adresse valide enregistrée');

-- ─── (20)-(24) admin ────────────────────────────────────────────────
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000c1"}';
select throws_ok(format($$select public.admin_update_gift_claim(%L,'ship')$$, (select id from _ids where k='r3')),
  '42501', null, 'un admin d''un autre pays ne peut pas agir');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000b3"}';
select throws_ok(format($$select public.admin_update_gift_claim(%L,'deliver')$$, (select id from _ids where k='r3')),
  '42501', null, 'un joueur ne peut pas marquer son lot livré');
set local request.jwt.claims = '{"sub":"9e000000-0000-0000-0000-0000000000c0"}';
select lives_ok(format($$select public.admin_update_gift_claim(%L,'ship','Livreur : 699 11 22 33')$$, (select id from _ids where k='r3')),
  'l''admin du pays marque le lot expédié');
select lives_ok(format($$select public.admin_update_gift_claim(%L,'deliver')$$, (select id from _ids where k='r3')),
  'puis livré');
select throws_ok(format($$select public.admin_update_gift_claim(%L,'cancel','x')$$, (select id from _ids where k='r3')),
  '42501', null, 'un lot livré ne peut plus être annulé');
reset role;

select is((select count(*)::int from admin_audit_log
            where target_type='gift_claim' and target_id=(select id from _ids where k='r3')), 2,
  'chaque action admin est journalisée');

-- ─── (26)-(28) échéances ────────────────────────────────────────────
update gift_claims set status='awaiting_winner', deadline_at=now()+interval '3 days',
       reminder_sent_at=null, recipient_name=null, recipient_phone=null,
       delivery_city=null, delivery_address=null
 where id=(select id from _ids where k='r3');
select is(public.process_gift_claim_deadlines(), 1, 'rappel envoyé à 3 jours de l''échéance');
update gift_claims set deadline_at=now()-interval '1 minute'
 where id=(select id from _ids where k='r3');
select is(public.process_gift_claim_deadlines(), 1, 'échéance dépassée : lot expiré');
select is((select status from gift_claims where id=(select id from _ids where k='r3')),
  'expired', 'statut « expiré »');

select * from finish();
rollback;
