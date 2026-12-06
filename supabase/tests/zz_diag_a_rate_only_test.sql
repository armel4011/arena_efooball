-- Diagnostic (branche jetable, base = main) : appel interdit DIRECT, comme
-- le ferait l'API REST (pas de bloc d'exception). Attendu : simple erreur
-- « permission denied », pas de plantage du serveur.
begin;
select plan(1);
set local role authenticated;
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select public.assign_anticheat_plan('00000000-0000-0000-0000-000000000000'::uuid);
select * from finish();
rollback;
