-- public_profiles est une vue simple appartenant à postgres : Postgres la rend
-- modifiable, et les droits par défaut de Supabase ouvraient l'écriture à
-- anon/authenticated en contournant la RLS de profiles. Lecture seule.
revoke insert, update, delete, truncate on public.public_profiles
  from public, anon, authenticated;
