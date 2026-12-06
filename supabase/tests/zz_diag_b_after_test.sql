-- Témoin : si la base est encore debout après le fichier A, ce test passe.
begin;
select plan(1);
select ok(true, 'diag : la base répond encore');
select * from finish();
rollback;
