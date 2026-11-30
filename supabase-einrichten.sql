-- =====================================================================
--  Live-Umfrage-Tool: einmalige Einrichtung in Supabase
--  So geht es: Supabase-Dashboard -> SQL Editor -> "New query"
--  -> diesen kompletten Text einfügen -> "Run".
--  Das Skript darf mehrfach ausgeführt werden, vorhandene Umfragen bleiben.
--  Stand: mit Fragenreihen (ein QR-Code für mehrere Fragen).
-- =====================================================================

create table if not exists public.umfragen (
  code         text primary key,
  frage        text not null,
  typ          text not null check (typ in ('einfach','mehrfach','skala','wolke')),
  optionen     jsonb not null default '[]'::jsonb,
  offen        boolean not null default true,
  runde        integer not null default 1,
  ausgeblendet jsonb not null default '[]'::jsonb,
  mod_hash     text not null,
  erstellt     timestamptz not null default now()
);

create table if not exists public.reihen (
  code     text primary key,
  titel    text not null,
  position integer not null default 1,   -- welche Frage gerade aktiv ist (1, 2, 3 ...)
  mod_hash text not null,
  erstellt timestamptz not null default now()
);

-- Fragenreihe: Fragen gehören optional zu einer Reihe (ein QR-Code für mehrere Fragen)
alter table public.umfragen add column if not exists reihe text references public.reihen(code) on delete cascade;
alter table public.umfragen add column if not exists position integer;
create index if not exists umfragen_reihe_idx on public.umfragen(reihe, position);

create table if not exists public.stimmen (
  code    text not null references public.umfragen(code) on delete cascade,
  runde   integer not null,
  geraet  text not null,
  antwort jsonb not null,
  zeit    timestamptz not null default now(),
  primary key (code, runde, geraet)
);

-- Kein direkter Zugriff von außen: Row Level Security an, keine Regeln.
-- Alles läuft ausschließlich über die Funktionen unten.
alter table public.umfragen enable row level security;
alter table public.stimmen  enable row level security;
alter table public.reihen   enable row level security;
revoke all on public.reihen   from anon, authenticated;
revoke all on public.umfragen from anon, authenticated;
revoke all on public.stimmen  from anon, authenticated;

-- ---------------------------------------------------------------------
-- Hilfsfunktionen (nicht von außen aufrufbar)
-- ---------------------------------------------------------------------
create or replace function public._umfrage_hash(p_mod text)
returns text language sql immutable as $$
  select encode(sha256(convert_to(coalesce(p_mod,''), 'UTF8')), 'hex')
$$;

create or replace function public._umfrage_pruefen(p_code text, p_mod text)
returns public.umfragen language plpgsql security definer set search_path = public as $$
declare u public.umfragen;
begin
  select * into u from umfragen where code = upper(trim(p_code));
  if not found then raise exception 'Umfrage nicht gefunden'; end if;
  if length(coalesce(p_mod,'')) < 16 or u.mod_hash <> _umfrage_hash(p_mod) then
    raise exception 'Kein Zugriff: falscher Moderations-Schlüssel';
  end if;
  return u;
end $$;

-- neuer Code, eindeutig über Umfragen und Reihen
create or replace function public._neuer_code()
returns text language plpgsql security definer set search_path = public as $$
declare zeichen constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; neu text; i int; versuch int := 0;
begin
  loop
    neu := '';
    for i in 1..4 loop neu := neu || substr(zeichen, 1 + floor(random() * length(zeichen))::int, 1); end loop;
    exit when not exists (select 1 from umfragen where code = neu) and not exists (select 1 from reihen where code = neu);
    versuch := versuch + 1;
    if versuch > 50 then raise exception 'Kein freier Code gefunden'; end if;
  end loop;
  return neu;
end $$;

-- Code auflösen: Reihe -> aktuelle Frage; Einzelumfrage -> sich selbst
create or replace function public._aufloesen(p_code text, out u_code text, out reihe jsonb)
language plpgsql stable security definer set search_path = public as $$
declare r reihen; gesamt int; nr int;
begin
  select * into r from reihen where code = upper(trim(coalesce(p_code,'')));
  if not found then u_code := upper(trim(coalesce(p_code,''))); reihe := null; return; end if;
  select count(*) into gesamt from umfragen where umfragen.reihe = r.code;
  nr := least(greatest(r.position, 1), greatest(gesamt, 1));
  select code into u_code from umfragen where umfragen.reihe = r.code order by position, erstellt offset nr - 1 limit 1;
  reihe := jsonb_build_object('code', r.code, 'titel', r.titel, 'nr', case when gesamt = 0 then 0 else nr end, 'gesamt', gesamt);
end $$;

-- ---------------------------------------------------------------------
-- 0. Fragenreihe anlegen
-- ---------------------------------------------------------------------
create or replace function public.reihe_anlegen(p_titel text, p_mod text)
returns json language plpgsql security definer set search_path = public as $$
declare neu text;
begin
  p_titel := trim(coalesce(p_titel,''));
  if length(p_titel) < 1 or length(p_titel) > 120 then raise exception 'Der Titel muss 1 bis 120 Zeichen haben'; end if;
  if length(coalesce(p_mod,'')) < 16 then raise exception 'Moderations-Schlüssel fehlt'; end if;
  if (select count(*) from reihen where erstellt > now() - interval '1 hour') > 100 then
    raise exception 'Zu viele neue Reihen in kurzer Zeit. Bitte später erneut versuchen.';
  end if;
  neu := _neuer_code();
  insert into reihen(code, titel, mod_hash) values (neu, p_titel, _umfrage_hash(p_mod));
  return json_build_object('code', neu);
end $$;

-- ---------------------------------------------------------------------
-- 1. Umfrage anlegen
-- ---------------------------------------------------------------------
drop function if exists public.umfrage_anlegen(text, text, jsonb, text);
create or replace function public.umfrage_anlegen(p_frage text, p_typ text, p_optionen jsonb, p_mod text, p_reihe text default null)
returns json language plpgsql security definer set search_path = public as $$
declare
  neu text; n int; opt jsonb := coalesce(p_optionen, '[]'::jsonb); r reihen; pos int := null;
begin
  p_frage := trim(coalesce(p_frage,''));
  if length(p_frage) < 1 or length(p_frage) > 300 then raise exception 'Die Frage muss 1 bis 300 Zeichen haben'; end if;
  if p_typ not in ('einfach','mehrfach','skala','wolke') then raise exception 'Unbekannter Fragetyp'; end if;
  if length(coalesce(p_mod,'')) < 16 then raise exception 'Moderations-Schlüssel fehlt'; end if;
  if jsonb_typeof(opt) <> 'array' then raise exception 'Antworten müssen eine Liste sein'; end if;
  n := jsonb_array_length(opt);
  if p_typ in ('einfach','mehrfach') and (n < 2 or n > 12) then raise exception 'Bitte 2 bis 12 Antworten angeben'; end if;
  if p_typ = 'skala' and n <> 2 then raise exception 'Die Skala braucht genau 2 Beschriftungen'; end if;
  if p_typ = 'wolke' then opt := '[]'::jsonb; end if;
  if exists (select 1 from jsonb_array_elements(opt) e where jsonb_typeof(e) <> 'string' or length(e #>> '{}') > 80) then
    raise exception 'Jede Antwort darf höchstens 80 Zeichen haben';
  end if;
  if (select count(*) from umfragen where erstellt > now() - interval '1 hour') > 300 then
    raise exception 'Zu viele neue Umfragen in kurzer Zeit. Bitte später erneut versuchen.';
  end if;
  if nullif(trim(coalesce(p_reihe,'')), '') is not null then
    select * into r from reihen where code = upper(trim(p_reihe));
    if not found then raise exception 'Fragenreihe nicht gefunden'; end if;
    if r.mod_hash <> _umfrage_hash(p_mod) then raise exception 'Kein Zugriff: falscher Moderations-Schlüssel'; end if;
    if (select count(*) from umfragen where reihe = r.code) >= 30 then raise exception 'Eine Reihe hat höchstens 30 Fragen'; end if;
    select coalesce(max(position), 0) + 1 into pos from umfragen where reihe = r.code;
  end if;
  neu := _neuer_code();
  insert into umfragen(code, frage, typ, optionen, mod_hash, reihe, position)
  values (neu, p_frage, p_typ, opt, _umfrage_hash(p_mod), r.code, pos);
  return json_build_object('code', neu, 'reihe', r.code);
end $$;

-- ---------------------------------------------------------------------
-- 2. Umfrage laden (für die Abstimmseite, ohne Geheimnisse)
-- ---------------------------------------------------------------------
create or replace function public.umfrage_laden(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare kx record; u umfragen;
begin
  kx := _aufloesen(p_code);
  if kx.reihe is not null and kx.u_code is null then return json_build_object('leer', true, 'reihe', kx.reihe); end if;
  select * into u from umfragen where code = kx.u_code;
  if not found then return null; end if;
  return json_build_object('code', u.code, 'frage', u.frage, 'typ', u.typ, 'optionen', u.optionen, 'offen', u.offen, 'runde', u.runde, 'reihe', kx.reihe);
end $$;

-- ---------------------------------------------------------------------
-- 3. Stimme abgeben (erneutes Abstimmen überschreibt die alte Stimme)
-- ---------------------------------------------------------------------
create or replace function public.stimme_abgeben(p_code text, p_geraet text, p_antwort jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  u umfragen; n int; a jsonb := '[]'::jsonb; e jsonb; w text; k int;
  sperre constant text[] := array['arsch','fick','fotze','hure','nazi','neger','nigger','schlampe','wichser','hitler','fuck','shit','bitch','cunt','porn'];
begin
  select * into u from umfragen where code = upper(trim(p_code));
  if not found then raise exception 'Umfrage nicht gefunden'; end if;
  if not u.offen then raise exception 'Die Umfrage ist geschlossen'; end if;
  if length(coalesce(p_geraet,'')) < 8 or length(p_geraet) > 64 then raise exception 'Ungültiges Gerät'; end if;
  if p_antwort is null or jsonb_typeof(p_antwort) <> 'array' then raise exception 'Ungültige Antwort'; end if;
  n := jsonb_array_length(u.optionen);

  if u.typ in ('einfach','mehrfach','skala') then
    for e in select * from jsonb_array_elements(p_antwort) loop
      if jsonb_typeof(e) <> 'number' then raise exception 'Ungültige Antwort'; end if;
      k := (e #>> '{}')::numeric::int;
      if u.typ = 'skala' and (k < 1 or k > 10) then raise exception 'Ungültige Antwort'; end if;
      if u.typ <> 'skala' and (k < 0 or k >= n) then raise exception 'Ungültige Antwort'; end if;
      if not a @> to_jsonb(k) then a := a || to_jsonb(k); end if;
    end loop;
    if jsonb_array_length(a) < 1 then raise exception 'Bitte eine Antwort wählen'; end if;
    if u.typ <> 'mehrfach' and jsonb_array_length(a) > 1 then raise exception 'Nur eine Antwort erlaubt'; end if;
  else
    for e in select * from jsonb_array_elements(p_antwort) loop
      if jsonb_typeof(e) <> 'string' then raise exception 'Ungültige Antwort'; end if;
      w := regexp_replace(trim(e #>> '{}'), '\s+', ' ', 'g');
      if length(w) = 0 then continue; end if;
      if length(w) > 30 then raise exception 'Höchstens 30 Zeichen pro Begriff'; end if;
      if exists (select 1 from unnest(sperre) s where lower(w) like '%' || s || '%') then continue; end if;
      if not a @> to_jsonb(w) then a := a || to_jsonb(w); end if;
    end loop;
    if jsonb_array_length(a) < 1 then raise exception 'Bitte mindestens einen Begriff eingeben'; end if;
    if jsonb_array_length(a) > 3 then raise exception 'Höchstens 3 Begriffe'; end if;
  end if;

  insert into stimmen(code, runde, geraet, antwort) values (u.code, u.runde, p_geraet, a)
  on conflict (code, runde, geraet) do update set antwort = excluded.antwort, zeit = now();
  return json_build_object('ok', true, 'runde', u.runde);
end $$;

-- ---------------------------------------------------------------------
-- 4. Ergebnis lesen (für die Live-Seite)
-- ---------------------------------------------------------------------
create or replace function public.umfrage_ergebnis(p_code text)
returns json language plpgsql stable security definer set search_path = public as $$
declare u umfragen; anz int; werte json; kx record;
begin
  kx := _aufloesen(p_code);
  if kx.reihe is not null and kx.u_code is null then return json_build_object('leer', true, 'reihe', kx.reihe); end if;
  select * into u from umfragen where code = kx.u_code;
  if not found then raise exception 'Umfrage nicht gefunden'; end if;
  select count(*) into anz from stimmen where code = u.code and runde = u.runde;
  if u.typ = 'wolke' then
    select coalesce(json_agg(json_build_object('wort', wort, 'anzahl', anzahl) order by anzahl desc, wort), '[]'::json) into werte
    from (
      select min(e) as wort, count(*) as anzahl
      from stimmen s, jsonb_array_elements_text(s.antwort) e
      where s.code = u.code and s.runde = u.runde
        and not (u.ausgeblendet ? lower(e))
      group by lower(e)
      order by count(*) desc, lower(e)
      limit 60
    ) t;
  else
    select coalesce(json_object_agg(k, c), '{}'::json) into werte
    from (
      select e::int as k, count(*) as c
      from stimmen s, jsonb_array_elements_text(s.antwort) e
      where s.code = u.code and s.runde = u.runde
      group by e::int
    ) t;
  end if;
  return json_build_object('code', u.code, 'frage', u.frage, 'typ', u.typ, 'optionen', u.optionen,
                           'offen', u.offen, 'runde', u.runde, 'anzahl', anz, 'werte', werte, 'reihe', kx.reihe);
end $$;

-- ---------------------------------------------------------------------
-- 5. Umfrage steuern (nur mit Moderations-Schlüssel)
--    Aktionen: oeffnen, schliessen, neue_runde, ausblenden, einblenden, loeschen
-- ---------------------------------------------------------------------
create or replace function public.umfrage_steuern(p_code text, p_mod text, p_aktion text, p_wert text default null)
returns json language plpgsql security definer set search_path = public as $$
declare u umfragen;
begin
  u := _umfrage_pruefen(p_code, p_mod);
  if p_aktion = 'oeffnen' then
    update umfragen set offen = true where code = u.code;
  elsif p_aktion = 'schliessen' then
    update umfragen set offen = false where code = u.code;
  elsif p_aktion = 'neue_runde' then
    update umfragen set runde = runde + 1, offen = true, ausgeblendet = '[]'::jsonb where code = u.code;
    delete from stimmen where code = u.code and runde <= u.runde;  -- alte Stimmen weg, Datenbank bleibt schlank
  elsif p_aktion = 'ausblenden' then
    if not (u.ausgeblendet ? lower(trim(coalesce(p_wert,'')))) then
      update umfragen set ausgeblendet = ausgeblendet || to_jsonb(lower(trim(coalesce(p_wert,'')))) where code = u.code;
    end if;
  elsif p_aktion = 'einblenden' then
    update umfragen set ausgeblendet = '[]'::jsonb where code = u.code;
  elsif p_aktion = 'loeschen' then
    delete from umfragen where code = u.code;
    return json_build_object('ok', true, 'geloescht', true);
  else
    raise exception 'Unbekannte Aktion';
  end if;
  return json_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------
-- 6. Fragenreihe steuern (nur mit Moderations-Schlüssel)
--    Aktionen: zeige (Nummer), weiter, zurueck, hoch (Code), runter (Code), umbenennen (Titel), loeschen
-- ---------------------------------------------------------------------
create or replace function public.reihe_steuern(p_code text, p_mod text, p_aktion text, p_wert text default null)
returns json language plpgsql security definer set search_path = public as $$
declare r reihen; gesamt int; f umfragen; nachbar umfragen;
begin
  select * into r from reihen where code = upper(trim(coalesce(p_code,'')));
  if not found then raise exception 'Fragenreihe nicht gefunden'; end if;
  if length(coalesce(p_mod,'')) < 16 or r.mod_hash <> _umfrage_hash(p_mod) then
    raise exception 'Kein Zugriff: falscher Moderations-Schlüssel';
  end if;
  select count(*) into gesamt from umfragen where reihe = r.code;
  if p_aktion = 'zeige' then
    if coalesce(p_wert,'') !~ '^[0-9]{1,3}$' then raise exception 'Ungültige Fragennummer'; end if;
    update reihen set position = least(greatest(p_wert::int, 1), greatest(gesamt, 1)) where code = r.code;
  elsif p_aktion = 'weiter' then
    update reihen set position = least(greatest(position, 1) + 1, greatest(gesamt, 1)) where code = r.code;
  elsif p_aktion = 'zurueck' then
    update reihen set position = greatest(least(position, greatest(gesamt, 1)) - 1, 1) where code = r.code;
  elsif p_aktion in ('hoch', 'runter') then
    select * into f from umfragen where code = upper(trim(coalesce(p_wert,''))) and reihe = r.code;
    if not found then raise exception 'Frage nicht in dieser Reihe'; end if;
    if p_aktion = 'hoch' then
      select * into nachbar from umfragen where reihe = r.code and (position, erstellt) < (f.position, f.erstellt) order by position desc, erstellt desc limit 1;
    else
      select * into nachbar from umfragen where reihe = r.code and (position, erstellt) > (f.position, f.erstellt) order by position, erstellt limit 1;
    end if;
    if found then
      update umfragen set position = nachbar.position where code = f.code;
      update umfragen set position = f.position where code = nachbar.code;
      if nachbar.position = f.position then  -- gleiche Nummer: eindeutig machen
        update umfragen set position = case when p_aktion = 'hoch' then f.position - 1 else f.position + 1 end where code = f.code;
      end if;
    end if;
  elsif p_aktion = 'umbenennen' then
    if length(trim(coalesce(p_wert,''))) < 1 or length(trim(p_wert)) > 120 then raise exception 'Der Titel muss 1 bis 120 Zeichen haben'; end if;
    update reihen set titel = trim(p_wert) where code = r.code;
  elsif p_aktion = 'loeschen' then
    delete from reihen where code = r.code;
    return json_build_object('ok', true, 'geloescht', true);
  else
    raise exception 'Unbekannte Aktion';
  end if;
  select * into r from reihen where code = r.code;
  return json_build_object('ok', true, 'nr', least(r.position, greatest(gesamt, 1)), 'gesamt', gesamt);
end $$;

-- ---------------------------------------------------------------------
-- 7. Meine Umfragen und Reihen (Liste für die Zentrale, nur mit Moderations-Schlüssel)
-- ---------------------------------------------------------------------
drop function if exists public.meine_umfragen(text);
create or replace function public.meine_umfragen(p_mod text)
returns json language sql stable security definer set search_path = public as $$
  with f as (
    select u.*, (select count(*) from stimmen s where s.code = u.code and s.runde = u.runde) as anzahl
    from umfragen u
    where length(coalesce(p_mod,'')) >= 16 and u.mod_hash = _umfrage_hash(p_mod)
  )
  select json_build_object(
    'umfragen', coalesce((select json_agg(json_build_object(
        'code', code, 'frage', frage, 'typ', typ, 'optionen', optionen, 'offen', offen, 'runde', runde,
        'erstellt', erstellt, 'anzahl', anzahl) order by erstellt desc) from f where reihe is null), '[]'::json),
    'reihen', coalesce((select json_agg(json_build_object(
        'code', r.code, 'titel', r.titel, 'position', r.position, 'erstellt', r.erstellt,
        'fragen', coalesce((select json_agg(json_build_object(
            'code', code, 'frage', frage, 'typ', typ, 'optionen', optionen, 'offen', offen, 'runde', runde, 'anzahl', anzahl)
            order by position, erstellt) from f where f.reihe = r.code), '[]'::json))
        order by r.erstellt desc)
      from reihen r where length(coalesce(p_mod,'')) >= 16 and r.mod_hash = _umfrage_hash(p_mod)), '[]'::json)
  )
$$;

-- ---------------------------------------------------------------------
-- Rechte: nur die öffentlichen Funktionen sind von außen aufrufbar
-- ---------------------------------------------------------------------
revoke all on function public._umfrage_hash(text) from public, anon, authenticated;
revoke all on function public._umfrage_pruefen(text, text) from public, anon, authenticated;
revoke all on function public._neuer_code() from public, anon, authenticated;
revoke all on function public._aufloesen(text) from public, anon, authenticated;
revoke all on function public.reihe_anlegen(text, text) from public;
revoke all on function public.reihe_steuern(text, text, text, text) from public;
revoke all on function public.umfrage_anlegen(text, text, jsonb, text, text) from public;
revoke all on function public.umfrage_laden(text) from public;
revoke all on function public.stimme_abgeben(text, text, jsonb) from public;
revoke all on function public.umfrage_ergebnis(text) from public;
revoke all on function public.umfrage_steuern(text, text, text, text) from public;
revoke all on function public.meine_umfragen(text) from public;
grant execute on function public.reihe_anlegen(text, text) to anon, authenticated;
grant execute on function public.reihe_steuern(text, text, text, text) to anon, authenticated;
grant execute on function public.umfrage_anlegen(text, text, jsonb, text, text) to anon, authenticated;
grant execute on function public.umfrage_laden(text) to anon, authenticated;
grant execute on function public.stimme_abgeben(text, text, jsonb) to anon, authenticated;
grant execute on function public.umfrage_ergebnis(text) to anon, authenticated;
grant execute on function public.umfrage_steuern(text, text, text, text) to anon, authenticated;
grant execute on function public.meine_umfragen(text) to anon, authenticated;
