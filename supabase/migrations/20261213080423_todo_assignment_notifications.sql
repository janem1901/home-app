-- Push notification when a to-do is assigned (CLAUDE.md §8, phase 6).
--
-- On INSERT and on a change of assigned_to the database sends a message through
-- pg_net to the personal ntfy topic (notification_settings) of:
-- * the assignee, unless the person assigned the to-do to themselves
-- * for «beide» (assigned_to NULL): every member except the person making the change
-- Members without a topic get nothing. pg_net queues the request and sends it after
-- the commit, so an unreachable ntfy server never blocks saving a to-do.

create extension if not exists pg_net;

create function private.notify_todo_assignment()
returns trigger
language plpgsql
-- Reads the topics of other members, which RLS hides from the person making the change.
security definer
set search_path = ''
as $$
declare
  v_actor      uuid := auth.uid();
  v_actor_name text;
  v_title      text;
  v_message    text;
  v_topic      text;
begin
  if tg_op = 'UPDATE' and new.assigned_to is not distinct from old.assigned_to then
    return null;
  end if;
  if new.is_done then
    return null;
  end if;

  select p.display_name into v_actor_name from public.profiles p where p.id = v_actor;

  v_title := case when new.assigned_to is null then 'To-do für euch beide' else 'To-do für dich' end;
  v_message := new.title
    || case when new.due_date is not null then ' · fällig ' || to_char(new.due_date, 'DD.MM.YYYY') else '' end
    || case when v_actor_name is not null then ' · von ' || v_actor_name else '' end;

  for v_topic in
    select n.ntfy_topic
      from public.profiles p
      join public.notification_settings n on n.user_id = p.id
     where p.household_id = new.household_id
       and (new.assigned_to is null or p.id = new.assigned_to)
       and p.id is distinct from v_actor
  loop
    perform net.http_post(
      url := 'https://ntfy.sh/',
      body := jsonb_build_object(
        'topic', v_topic,
        'title', v_title,
        'message', v_message,
        'tags', jsonb_build_array('memo')
      )
    );
  end loop;

  return null;
end;
$$;

revoke execute on function private.notify_todo_assignment() from public;

create trigger todos_notify_assignment
  after insert or update of assigned_to on public.todos
  for each row execute function private.notify_todo_assignment();
