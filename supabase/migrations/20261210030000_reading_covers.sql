begin;

alter table kofriends.status add column cover text
    check (char_length(cover) = 4608 and cover ~ '^[A-Za-z0-9+/]+$');

create function public.kofriends_publish_cover(p_revision integer, p_book text default null,
    p_title text default null, p_progress integer default null, p_cover text default null)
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
        insert into kofriends.status as current_status (owner, book, title, progress, cover)
        values (uid, p_book, p_title, p_progress, p_cover)
        on conflict (owner) do update set book = excluded.book, title = excluded.title,
            progress = excluded.progress,
            cover = coalesce(excluded.cover, case when current_status.book = excluded.book then current_status.cover end);
    end if;
    update kofriends.profile set revision = revision + 1 where id = uid;
    return true;
end;
$$;

-- Preserve the endpoint used by older devices.
create or replace function public.kofriends_publish(p_revision integer, p_book text default null,
    p_title text default null, p_progress integer default null)
returns boolean language sql security definer set search_path = '' as $$
    select public.kofriends_publish_cover(p_revision, p_book, p_title, p_progress);
$$;

create function public.kofriends_feed_with_covers()
returns table (id uuid, username text, title text, progress integer, cover text, is_self boolean)
language sql stable security definer set search_path = '' as $$
    select p.id, p.username, s.title, s.progress, s.cover, p.id = auth.uid()
    from (
        select auth.uid() as id
        union all
        select second_id from kofriends.friendship where first_id = auth.uid()
        union all
        select first_id from kofriends.friendship where second_id = auth.uid()
    ) visible
    join kofriends.profile p on p.id = visible.id
    left join kofriends.status s on s.owner = p.id and not p.paused
    order by (p.id = auth.uid()) desc, p.username, p.id;
$$;

revoke all on function public.kofriends_publish_cover(integer,text,text,integer,text),
    public.kofriends_feed_with_covers() from public, anon, authenticated;
grant execute on function public.kofriends_publish_cover(integer,text,text,integer,text),
    public.kofriends_feed_with_covers() to authenticated;

commit;
