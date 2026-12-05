-- ════════════════════════════════════════════════════════════════════
-- pgTAP — Lots physiques par rang (migration 20261205120000)
-- ════════════════════════════════════════════════════════════════════
--   * validation de prize_gifts (rang unique, titre, rang cadeau à 0 €) ;
--   * competition_has_prize compte les lots ;
--   * les lots sont figés en UPDATE sauf super-admin ;
--   * generate_payouts ne crée aucun versement pour un rang cadeau.
-- ════════════════════════════════════════════════════════════════════

begin;
select plan(10);

alter table public.notifications disable trigger trg_notifications_dispatch;

insert into auth.users(id) values
  ('9f000000-0000-0000-0000-0000000000a0'),  -- super-admin
  ('9f000000-0000-0000-0000-0000000000c0'),  -- admin CM
  ('9f000000-0000-0000-0000-0000000000b1'),  -- joueur rang 1
  ('9f000000-0000-0000-0000-0000000000b2');  -- joueur rang 2
insert into profiles(id,username,email,country_code,referral_code,role,is_active,permanent_ban,admin_allowed_countries) values
  ('9f000000-0000-0000-0000-0000000000a0','gp_sa','gpsa@ci.invalid','CM','GPSA','super_admin',true,false,null),
  ('9f000000-0000-0000-0000-0000000000c0','gp_cm','gpcm@ci.invalid','CM','GPCM','admin',true,false,array['CM']),
  ('9f000000-0000-0000-0000-0000000000b1','gp_p1','gpp1@ci.invalid','CM','GPP1','player',true,false,null),
  ('9f000000-0000-0000-0000-0000000000b2','gp_p2','gpp2@ci.invalid','CM','GPP2','player',true,false,null);

-- Compétition gratuite récompensée UNIQUEMENT par un lot.
insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution,prize_gifts) values
  ('9f000000-0000-0000-0000-0000000000d1','Lot seul','efootball','single_elimination','registration_open',now()+interval '1 day',4,0,'XAF','CM',false,0,'[]',
   '[{"rank":1,"title":"Console de jeu","estimated_value":300000}]');

-- Compétition mixte : 1er = lot, 2e = 20 000.
insert into competitions(id,name,game,format,status,start_date,max_players,registration_fee,registration_currency,country_code,auto_generate_bracket,prize_pool_local,prize_distribution,prize_gifts) values
  ('9f000000-0000-0000-0000-0000000000d2','Mixte','efootball','single_elimination','completed',now()-interval '1 day',4,1000,'XAF','CM',false,20000,'[0,20000]',
   '[{"rank":1,"title":"Maillot officiel","cash_alternative":25000}]');

-- (1)-(2) un lot suffit à faire une compétition « à prix »
select ok(public.competition_has_prize('9f000000-0000-0000-0000-0000000000d1'),
  'une compétition récompensée par un seul lot est une compétition à prix');
select ok(public.competition_has_prize('9f000000-0000-0000-0000-0000000000d2'),
  'compétition mixte à prix');

-- (3)-(6) validation
select throws_ok($$
  update competitions set prize_gifts='[{"rank":2,"title":"Casque"}]'
   where id='9f000000-0000-0000-0000-0000000000d2' $$,
  '23514', null, 'un rang cadeau ne peut pas avoir aussi un montant');
select throws_ok($$
  update competitions set prize_gifts='[{"rank":1,"title":"Casque"},{"rank":1,"title":"Sac"}]'
   where id='9f000000-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'deux lots pour le même rang refusés');
select throws_ok($$
  update competitions set prize_gifts='[{"rank":1,"title":"X"}]'
   where id='9f000000-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'titre trop court refusé');
select throws_ok($$
  update competitions set prize_gifts='[{"rank":1,"title":"Casque","photo_url":"http://x.test/a.png"}]'
   where id='9f000000-0000-0000-0000-0000000000d1' $$,
  '23514', null, 'photo hors https refusée');

-- (7)-(8) garde : seuls les super-admins changent les lots après création
create temp table _r(test text primary key, result text) on commit drop;
grant all on _r to authenticated;
set local role authenticated;

set local request.jwt.claims = '{"sub":"9f000000-0000-0000-0000-0000000000c0"}';
do $$ begin
  update public.competitions set prize_gifts='[{"rank":1,"title":"Téléphone"}]'
   where id='9f000000-0000-0000-0000-0000000000d1';
  insert into _r values ('admin','allowed');
exception when others then insert into _r values ('admin','blocked'); end $$;

set local request.jwt.claims = '{"sub":"9f000000-0000-0000-0000-0000000000a0"}';
do $$ begin
  update public.competitions set prize_gifts='[{"rank":1,"title":"Téléphone"}]'
   where id='9f000000-0000-0000-0000-0000000000d1';
  insert into _r values ('super','allowed');
exception when others then insert into _r values ('super','blocked'); end $$;

reset role;
select is((select result from _r where test='admin'), 'blocked',
  'un admin simple ne peut pas changer les lots');
select is((select result from _r where test='super'), 'allowed',
  'le super-admin peut changer les lots');

-- (9)-(10) versements : rien pour le rang cadeau, Mobile Money pour le 2e
insert into competition_registrations(competition_id,player_id,status,final_rank) values
  ('9f000000-0000-0000-0000-0000000000d2','9f000000-0000-0000-0000-0000000000b1','confirmed',1),
  ('9f000000-0000-0000-0000-0000000000d2','9f000000-0000-0000-0000-0000000000b2','confirmed',2);

set local request.jwt.claims = '{"sub":"9f000000-0000-0000-0000-0000000000a0"}';
select is(public.generate_payouts('9f000000-0000-0000-0000-0000000000d2'), 2,
  'un versement (le 2e) + une réclamation de lot (le 1er)');
select is((select count(*)::int from payouts
            where competition_id='9f000000-0000-0000-0000-0000000000d2' and rank=1), 0,
  'aucun versement d''argent pour le rang cadeau');

select * from finish();
rollback;
