begin;

-- Keep the old RPC signature for already-installed plugin versions.
create or replace function public.kofriends_profile(p_username text default null, p_enrollment uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    uid uuid := auth.uid();
    result jsonb;
begin
    if uid is null then
        raise exception 'Sign-in required' using errcode = '42501';
    end if;
    if p_username is not null and
        (char_length(btrim(p_username)) not between 1 and 40 or p_username ~ '[[:cntrl:]]') then
        raise exception 'Invalid username' using errcode = '22023';
    end if;

    if p_username is null then
        -- Avoid routine writes and preserve the existing profile and book key.
        insert into kofriends.profile (id, username) values (uid, 'Reader')
        on conflict (id) do nothing;
    else
        insert into kofriends.profile (id, username) values (uid, btrim(p_username))
        on conflict (id) do update set username = excluded.username;
    end if;

    select jsonb_build_object('username', username, 'book_secret', book_secret, 'paused', paused)
    into result from kofriends.profile where id = uid;
    return result;
end;
$$;

commit;
