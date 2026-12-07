-- ════════════════════════════════════════════════════════════════════
-- Date de naissance : garder l'existante sans erreur
-- ════════════════════════════════════════════════════════════════════
-- La page d'acceptation des CGU renvoie la date de naissance avec
-- l'acceptation. Depuis 20261207090000, une date différente de celle
-- enregistrée levait une erreur et bloquait l'acceptation (le joueur
-- restait sur la page). La date reste non modifiable par le joueur, mais
-- la valeur déjà enregistrée est conservée en silence : le reste de la
-- mise à jour (CGU, etc.) passe.
-- ════════════════════════════════════════════════════════════════════

create or replace function public.guard_profiles_identity()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_jwt_email text;
  v_adult_limit date := (current_date - interval '18 years')::date;
begin
  -- Service, cron et fonctions SECURITY DEFINER : non concernés.
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    v_jwt_email := nullif(btrim(auth.jwt() ->> 'email'), '');
    if v_jwt_email is not null then
      new.email := v_jwt_email;
    end if;
    new.anonymized_at := null;
    if new.birth_date is not null and new.birth_date > v_adult_limit then
      raise exception 'Inscription réservée aux personnes majeures (18 ans ou plus).'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if public.is_super_admin() then
    return new;
  end if;

  if new.referred_by   is distinct from old.referred_by
     or new.referral_code is distinct from old.referral_code
     or new.device_id     is distinct from old.device_id
     or new.email         is distinct from old.email
     or new.anonymized_at is distinct from old.anonymized_at
  then
    raise exception 'Modification interdite : champ d''identité protégé'
      using errcode = '42501';
  end if;

  if new.birth_date is distinct from old.birth_date then
    if old.birth_date is not null then
      -- Déjà renseignée : on garde l'ancienne valeur, sans bloquer le reste.
      new.birth_date := old.birth_date;
    elsif new.birth_date > v_adult_limit then
      raise exception 'ARENA est réservée aux personnes majeures (18 ans ou plus).'
        using errcode = '42501';
    end if;
  end if;

  return new;
end;
$$;
