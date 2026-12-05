-- Diagnostic (branche jetable) : appel interdit d'une fonction ANCIENNE
-- (assign_anticheat_plan, révoquée pour authenticated depuis longtemps).
begin;
select plan(1);
set local role authenticated;
set local request.jwt.claims = '{"sub":"5ec00000-0000-0000-0000-0000000000a1","role":"authenticated"}';
select throws_ok(
  $$select public.assign_anticheat_plan('00000000-0000-0000-0000-000000000000'::uuid)$$,
  '42501', null, 'diag : fonction ancienne interdite');
select * from finish();
rollback;
