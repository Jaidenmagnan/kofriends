-- Run as the project database owner. Fixtures are rolled back even on success.
begin;
insert into auth.users (id, email)
values ('00000000-0000-4000-8000-0000000000a1', 'kofriends-fixture-a@example.invalid'),
       ('00000000-0000-4000-8000-0000000000b2', 'kofriends-fixture-b@example.invalid'),
       ('00000000-0000-4000-8000-0000000000c3', 'kofriends-fixture-c@example.invalid');
set local role anon;
do $$
begin
    perform public.kofriends_feed();
    raise exception 'Anonymous feed succeeded';
exception when insufficient_privilege then null;
end;
$$;

set local role authenticated;
do $$
declare
    a uuid := '00000000-0000-4000-8000-0000000000a1';
    b uuid := '00000000-0000-4000-8000-0000000000b2';
    c uuid := '00000000-0000-4000-8000-0000000000c3';
    book text := repeat('a', 64);
    thumbnail text := repeat('A', 4608);
    revision integer;
    code uuid;
begin
    perform set_config('request.jwt.claim.sub', a::text, true);
    if (public.kofriends_profile()->>'username') is distinct from 'Reader' then
        raise exception 'New account did not get a profile';
    end if;
    perform public.kofriends_profile('Reader A');
    if (select id from public.kofriends_feed_with_covers() limit 1) is distinct from a then
        raise exception 'Own profile is not first';
    end if;
    code := public.kofriends_invite();
    revision := (public.kofriends_book(book)->>'revision')::integer;
    if public.kofriends_publish_cover(revision, book, 'Private title', 20, thumbnail) then
        raise exception 'Private book was published';
    end if;

    perform set_config('request.jwt.claim.sub', b::text, true);
    perform public.kofriends_profile('Reader B');
    if exists (select 1 from public.kofriends_feed()) then raise exception 'Pending friend visible'; end if;
    if not public.kofriends_accept(code) or public.kofriends_accept(code) then
        raise exception 'Invitation was not single-use';
    end if;

    perform set_config('request.jwt.claim.sub', a::text, true);
    perform public.kofriends_privacy(book, true);
    revision := (public.kofriends_book(book)->>'revision')::integer;
    if not public.kofriends_publish_cover(revision, book, 'Shared title', 42, thumbnail) then
        raise exception 'Shared book did not publish';
    end if;
    perform public.kofriends_profile('New name');
    if (public.kofriends_profile()->>'username') is distinct from 'New name' then
        raise exception 'Opening the existing profile reset its username';
    end if;

    perform set_config('request.jwt.claim.sub', b::text, true);
    if not exists (select 1 from public.kofriends_feed()
                   where id = a and username = 'New name' and title = 'Shared title' and progress = 42) then
        raise exception 'Friend feed did not reflect rename and progress';
    end if;

    if not exists (select 1 from public.kofriends_feed_with_covers()
                   where id = a and cover = thumbnail and not is_self) then
        raise exception 'Friend cover did not appear';
    end if;
    if (select id from public.kofriends_feed_with_covers() limit 1) is distinct from b then
        raise exception 'Own profile did not appear above friends';
    end if;

    perform set_config('request.jwt.claim.sub', c::text, true);
    if exists (select 1 from public.kofriends_feed_with_covers() where id = a) then
        raise exception 'Unrelated account can see the cover';
    end if;
    if exists (select 1 from public.kofriends_feed()) then raise exception 'Unrelated account can see feed'; end if;
    perform set_config('request.jwt.claim.sub', a::text, true);
    revision := (public.kofriends_book(book)->>'revision')::integer;
    perform public.kofriends_privacy(book, false);
    if public.kofriends_publish(revision, book, 'Stale title', 43) then raise exception 'Accepted stale write'; end if;
    perform set_config('request.jwt.claim.sub', b::text, true);
    if not exists (select 1 from public.kofriends_feed() where id = a and title is null and progress is null) then
        raise exception 'Private status was not withdrawn';
    end if;
    if exists (select 1 from public.kofriends_feed_with_covers() where id = a and cover is not null) then
        raise exception 'Private cover was not withdrawn';
    end if;

    perform set_config('request.jwt.claim.sub', a::text, true);
    perform public.kofriends_privacy(book, true);
    revision := (public.kofriends_book(book)->>'revision')::integer;
    perform public.kofriends_publish_cover(revision, book, 'Shared again', 50, thumbnail);
    perform public.kofriends_privacy(p_paused => true);
    revision := (public.kofriends_book(book)->>'revision')::integer;
    if public.kofriends_publish(revision, book, 'While paused', 51) then raise exception 'Pause was bypassed'; end if;
    perform public.kofriends_privacy(p_paused => false);
    perform set_config('request.jwt.claim.sub', b::text, true);
    if not exists (select 1 from public.kofriends_feed() where id = a and title is null) then
        raise exception 'Old status returned after resume';
    end if;

    perform public.kofriends_remove(a);
    if exists (select 1 from public.kofriends_feed()) then raise exception 'Removed friend visible'; end if;
end;
$$;
rollback;
