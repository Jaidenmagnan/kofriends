begin;

create schema kofriends;
revoke all on schema kofriends from public, anon, authenticated;

create table kofriends.profile (
    id uuid primary key references auth.users on delete cascade,
    username text,
    book_secret uuid not null default gen_random_uuid(),
    paused boolean not null default false,
    revision integer not null default 0
);

create table kofriends.enrollment (
    code uuid primary key default gen_random_uuid(),
    expires timestamptz not null default now() + interval '1 day'
);

create table kofriends.invitation (
    code uuid primary key default gen_random_uuid(),
    owner uuid not null unique references kofriends.profile on delete cascade,
    expires timestamptz not null default now() + interval '1 day'
);

create table kofriends.friendship (
    first_id uuid references kofriends.profile on delete cascade,
    second_id uuid references kofriends.profile on delete cascade,
    primary key (first_id, second_id),
    check (first_id < second_id)
);
create index on kofriends.friendship (second_id);

create table kofriends.shared_book (
    owner uuid references kofriends.profile on delete cascade,
    book text check (book ~ '^[a-f0-9]{64}$'),
    primary key (owner, book)
);

create table kofriends.status (
    owner uuid primary key,
    book text not null,
    title text not null check (char_length(title) between 1 and 300),
    progress integer not null check (progress between 0 and 100),
    foreign key (owner, book) references kofriends.shared_book on delete cascade
);

create function public.kofriends_profile(p_username text default null, p_enrollment uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
    uid uuid := auth.uid();
    result jsonb;
begin
    if p_username is not null then
        if char_length(btrim(p_username)) not between 1 and 40 or p_username ~ '[[:cntrl:]]' then
            raise exception 'Invalid username' using errcode = '22023';
        end if;
        update kofriends.profile set username = btrim(p_username) where id = uid;
        if not found then
            delete from kofriends.enrollment where code = p_enrollment and expires > now();
            if not found then
                raise exception 'Enrollment invitation required' using errcode = '42501';
            end if;
            insert into kofriends.profile (id, username) values (uid, btrim(p_username));
        end if;
    end if;
    select jsonb_build_object('username', username, 'book_secret', book_secret, 'paused', paused)
    into result from kofriends.profile where id = uid;
    return coalesce(result, '{}'::jsonb);
end;
$$;

create function public.kofriends_invite()
returns uuid language sql security definer set search_path = '' as $$
    insert into kofriends.invitation (owner) values (auth.uid())
    on conflict (owner) do update set code = gen_random_uuid(), expires = now() + interval '1 day'
    returning code;
$$;

create function public.kofriends_accept(p_code uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    uid uuid := auth.uid();
    inviter uuid;
begin
    delete from kofriends.invitation where code = p_code and owner <> uid and expires > now()
    returning owner into inviter;
    if not found then return false; end if;
    insert into kofriends.friendship values (least(uid, inviter), greatest(uid, inviter))
    on conflict do nothing;
    return true;
end;
$$;

create function public.kofriends_remove(p_friend uuid)
returns void language sql security definer set search_path = '' as $$
    delete from kofriends.friendship
    where first_id = least(auth.uid(), p_friend) and second_id = greatest(auth.uid(), p_friend);
$$;

create function public.kofriends_feed()
returns table (id uuid, username text, title text, progress integer)
language sql stable security definer set search_path = '' as $$
    select p.id, p.username, s.title, s.progress
    from (
        select second_id as id from kofriends.friendship where first_id = auth.uid()
        union all
        select first_id from kofriends.friendship where second_id = auth.uid()
    ) friends
    join kofriends.profile p on p.id = friends.id
    left join kofriends.status s on s.owner = p.id and not p.paused
    order by p.username, p.id;
$$;

create function public.kofriends_book(p_book text)
returns jsonb language sql stable security definer set search_path = '' as $$
    select jsonb_build_object('revision', revision, 'paused', paused, 'shared',
        exists(select 1 from kofriends.shared_book where owner = p.id and book = p_book))
    from kofriends.profile p where p.id = auth.uid();
$$;

create function public.kofriends_privacy(p_book text default null, p_shared boolean default null,
    p_paused boolean default null)
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
    if (p_book is null) <> (p_shared is null) or (p_shared is null and p_paused is null) then
        raise exception 'Invalid privacy change' using errcode = '22023';
    end if;
    update kofriends.profile set revision = revision + 1, paused = coalesce(p_paused, paused)
    where id = uid;
    if p_shared then
        insert into kofriends.shared_book values (uid, p_book) on conflict do nothing;
    elsif p_shared = false then
        delete from kofriends.shared_book where owner = uid and book = p_book;
    end if;
    if p_paused then delete from kofriends.status where owner = uid; end if;
end;
$$;

create function public.kofriends_publish(p_revision integer, p_book text default null,
    p_title text default null, p_progress integer default null)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    uid uuid := auth.uid();
    account kofriends.profile;
begin
    select * into account from kofriends.profile where id = uid for update;
    if not found or account.revision is distinct from p_revision then return false; end if;
    if p_book is null then
        delete from kofriends.status where owner = uid;
    elsif account.paused or not exists (select 1 from kofriends.shared_book where owner = uid and book = p_book) then
        return false;
    else
        insert into kofriends.status values (uid, p_book, p_title, p_progress)
        on conflict (owner) do update
        set book = excluded.book, title = excluded.title, progress = excluded.progress;
    end if;
    update kofriends.profile set revision = revision + 1 where id = uid;
    return true;
end;
$$;

do $$
declare rpc regprocedure;
begin
    foreach rpc in array array[
        'public.kofriends_profile(text,uuid)', 'public.kofriends_invite()', 'public.kofriends_accept(uuid)',
        'public.kofriends_remove(uuid)', 'public.kofriends_feed()', 'public.kofriends_book(text)',
        'public.kofriends_privacy(text,boolean,boolean)', 'public.kofriends_publish(integer,text,text,integer)'
    ]::regprocedure[] loop
        execute format('revoke all on function %s from public, anon, authenticated', rpc);
        execute format('grant execute on function %s to authenticated', rpc);
    end loop;
end;
$$;

commit;
