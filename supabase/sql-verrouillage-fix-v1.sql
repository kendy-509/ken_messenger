-- Ken Messenger — Koreksyon verrouillage diskisyon (v1)
-- Kouri l nan Supabase Ken Messenger > SQL Editor > Run.
--
-- Kòz erè a: sou Supabase, fonksyon hash pgcrypto yo (crypt, gen_salt)
-- rete nan schema "extensions", pa nan "public". Fonksyon
-- set_chat_lock / verify_chat_lock yo te gen search_path = public
-- sèlman, kidonk sèvè a pa t jwenn crypt/gen_salt epi li te refize
-- (« Une erreur est survenue » nan app la).
-- Koreksyon an: search_path = public, extensions nan 2 fonksyon yo.
-- Anyen lòt pa chanje: menm tab, menm RLS, menm hash bcrypt.

create or replace function public.set_chat_lock(
  conv uuid,
  new_password text,
  new_keyword text
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if auth.uid() is null
     or not public.is_conversation_participant(conv) then
    raise exception 'Discussion introuvable.';
  end if;
  if char_length(coalesce(new_password, '')) < 4 then
    raise exception 'Mot de passe trop court (4 caractères minimum).';
  end if;
  if char_length(coalesce(new_keyword, '')) < 3 then
    raise exception 'Mot-clé trop court (3 caractères minimum).';
  end if;
  insert into public.chat_locks
    (user_id, conversation_id, password_hash, keyword_hash)
  values (
    auth.uid(),
    conv,
    crypt(new_password, gen_salt('bf')),
    crypt(lower(trim(new_keyword)), gen_salt('bf'))
  )
  on conflict (user_id, conversation_id) do update
    set password_hash = excluded.password_hash,
        keyword_hash = excluded.keyword_hash;
end;
$$;

create or replace function public.verify_chat_lock(conv uuid, secret text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
stable
as $$
declare
  row_lock public.chat_locks%rowtype;
begin
  if auth.uid() is null or secret is null then
    return false;
  end if;
  select * into row_lock
  from public.chat_locks
  where user_id = auth.uid() and conversation_id = conv;
  if not found then
    return true;
  end if;
  return row_lock.password_hash = crypt(secret, row_lock.password_hash)
      or row_lock.keyword_hash = crypt(lower(trim(secret)), row_lock.keyword_hash);
end;
$$;

revoke all on function public.set_chat_lock(uuid, text, text) from public;
revoke all on function public.verify_chat_lock(uuid, text) from public;
grant execute on function public.set_chat_lock(uuid, text, text)
  to authenticated;
grant execute on function public.verify_chat_lock(uuid, text)
  to authenticated;
