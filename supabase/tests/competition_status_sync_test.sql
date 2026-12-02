-- pgTAP — statut des compétitions (20261202170000) : inscriptions fermées
-- quand la compétition est pleine, tableau généré, échec de génération visible.
begin;
select plan(7);
alter table public.notifications disable trigger trg_notifications_dispatch;
create function pg_temp.t(p_l text, a text, b text) returns text language sql as $$ select is(a, b, p_l) $$;
create function pg_temp.u(i int) returns uuid language sql immutable as $$ select ('c6000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid $$;

insert into auth.users(id) select pg_temp.u(i) from unnest(array[1,2,3]) i;
insert into public.profiles(id, username, email, country_code, referral_code, role)
  select pg_temp.u(i), 'css_' || i, 'css_' || i || '@ci.invalid', 'CM', 'CSSX' || i, 'player'::public.user_role
    from unnest(array[1,2,3]) i;

insert into public.competitions(id, name, game, format, status, start_date, max_players, registration_fee,
  registration_currency, country_code, auto_generate_bracket, prize_pool_local, prize_distribution)
values
  (pg_temp.u(501), 'CSS manuel', 'efootball', 'single_elimination', 'registration_open', now() + interval '1 day', 2, 0, 'XAF', 'CM', false, 0, '[]'),
  (pg_temp.u(502), 'CSS auto', 'efootball', 'single_elimination', 'registration_open', now() + interval '1 day', 2, 0, 'XAF', 'CM', true, 0, '[]'),
  (pg_temp.u(503), 'CSS echec', 'efootball', 'single_elimination', 'registration_open', now() + interval '1 day', 2, 0, 'XAF', 'CM', true, 0, '[]'),
  (pg_temp.u(504), 'CSS attente', 'efootball', 'single_elimination', 'registration_open', now() + interval '1 day', 2, 0, 'XAF', 'CM', false, 0, '[]');

-- Génération auto désactivée : pleine → inscriptions fermées, pas de tableau.
insert into public.competition_registrations(competition_id, player_id, status)
  values (pg_temp.u(501), pg_temp.u(1), 'confirmed');
select pg_temp.t('une place libre', (select status::text from public.competitions where id = pg_temp.u(501)), 'registration_open');
insert into public.competition_registrations(competition_id, player_id, status)
  values (pg_temp.u(501), pg_temp.u(2), 'confirmed');
select pg_temp.t('pleine : fermee', (select status::text from public.competitions where id = pg_temp.u(501)), 'registration_closed');

-- Génération auto : pleine → tableau généré, compétition en cours.
insert into public.competition_registrations(competition_id, player_id, status)
  values (pg_temp.u(502), pg_temp.u(1), 'confirmed'), (pg_temp.u(502), pg_temp.u(2), 'confirmed');
select pg_temp.t('auto : en cours', (select status::text || (select count(*) from public.matches where competition_id = pg_temp.u(502))::text
  from public.competitions where id = pg_temp.u(502)), 'ongoing1');

-- Inscription en attente de paiement : ne compte pas.
insert into public.competition_registrations(competition_id, player_id, status)
  values (pg_temp.u(504), pg_temp.u(1), 'confirmed'), (pg_temp.u(504), pg_temp.u(2), 'pending');
select pg_temp.t('attente : ouverte', (select status::text from public.competitions where id = pg_temp.u(504)), 'registration_open');
update public.competition_registrations set status = 'confirmed'
 where competition_id = pg_temp.u(504) and player_id = pg_temp.u(2);
select pg_temp.t('confirmee : fermee', (select status::text from public.competitions where id = pg_temp.u(504)), 'registration_closed');

-- Échec de génération (forcé) : visible dans last_bracket_error.
create function public._css_fail() returns trigger language plpgsql as $$
begin raise exception 'echec force'; end $$;
create trigger zz_css_fail before insert on public.matches
  for each row when (new.competition_id = 'c6000000-0000-0000-0000-000000000503')
  execute function public._css_fail();
insert into public.competition_registrations(competition_id, player_id, status)
  values (pg_temp.u(503), pg_temp.u(1), 'confirmed'), (pg_temp.u(503), pg_temp.u(2), 'confirmed');
select pg_temp.t('echec visible', (select (last_bracket_error like 'generation: %echec force%')::text
  from public.competitions where id = pg_temp.u(503)), 'true');
select pg_temp.t('echec : fermee sans tableau', (select status::text || (select count(*) from public.matches where competition_id = pg_temp.u(503))::text
  from public.competitions where id = pg_temp.u(503)), 'registration_closed0');

select * from finish();
rollback;
