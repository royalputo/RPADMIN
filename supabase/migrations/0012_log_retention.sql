-- RpAdmin — Dev By Royalputo
-- Retention: logs and audit history are kept for 7 days, body cam frames are
-- transient (never backed up) and live for 2 minutes. The connector purges
-- through this RPC every minute.

create or replace function purge_old_logs(p_server uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_agent uuid := agent_server_id();
begin
  if v_agent is null or v_agent <> p_server then
    raise exception 'forbidden';
  end if;

  -- Body cam frames are never backed up: 2 minutes of life is plenty for the
  -- live view.
  delete from player_frames
   where server_id = p_server
     and created_at < now() - interval '2 minutes';

  -- Activity, audit trail and command history: 7 days.
  delete from activity where server_id = p_server and created_at < now() - interval '7 days';
  delete from audit    where server_id = p_server and created_at < now() - interval '7 days';
  delete from commands where server_id = p_server and created_at < now() - interval '7 days';
end;
$$;

-- Purge-friendly indexes (server_id + time).
create index if not exists activity_server_time_idx on activity (server_id, created_at);
create index if not exists audit_server_time_idx on audit (server_id, created_at);
create index if not exists commands_server_time_idx on commands (server_id, created_at);
create index if not exists player_frames_server_time_idx on player_frames (server_id, created_at);

revoke all on function purge_old_logs(uuid) from public;
grant execute on function purge_old_logs(uuid) to anon;
