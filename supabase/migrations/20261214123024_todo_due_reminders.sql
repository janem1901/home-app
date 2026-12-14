-- Daily reminder of the to-dos due today (CLAUDE.md §4, §8).
--
-- At 08:00 Swiss time every member gets one ntfy message on their personal topic,
-- listing their open to-dos due today: assigned to them or to «beide» (NULL).
-- Done to-dos, overdue to-dos and members without a topic get nothing.
--
-- pg_cron runs in UTC, while 08:00 Swiss time is 07:00 UTC in winter and 06:00 UTC
-- in summer. The job therefore starts at both times, and the function only sends
-- when it is 08:00 in Europe/Zurich, so exactly one of the two runs sends.

create function private.send_due_reminders(p_now timestamptz default now())
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_local timestamp := p_now at time zone 'Europe/Zurich';
  v_member record;
  v_sent integer := 0;
begin
  if extract(hour from v_local) <> 8 then
    return 0;
  end if;

  for v_member in
    select n.ntfy_topic,
           count(*) as todo_count,
           string_agg('• ' || t.title, E'\n' order by t.created_at, t.title) as titles
      from public.todos t
      join public.profiles p
        on p.household_id = t.household_id
       and (t.assigned_to is null or t.assigned_to = p.id)
      join public.notification_settings n on n.user_id = p.id
     where t.due_date = v_local::date
       and not t.is_done
     group by p.id, n.ntfy_topic
  loop
    perform net.http_post(
      url := 'https://ntfy.sh/',
      body := jsonb_build_object(
        'topic', v_member.ntfy_topic,
        'title', case when v_member.todo_count = 1 then '1 To-do heute fällig'
                      else v_member.todo_count || ' To-dos heute fällig' end,
        'message', v_member.titles,
        'tags', jsonb_build_array('calendar')
      )
    );
    v_sent := v_sent + 1;
  end loop;

  return v_sent;
end;
$$;

revoke execute on function private.send_due_reminders(timestamptz) from public;

select cron.schedule(
  'todo-due-reminders',
  '0 6,7 * * *',
  $$select private.send_due_reminders()$$
);
