-- =============================================================================
-- Mizan · 0002 · Shared Functions (timestamps, ownership, audit)
-- =============================================================================

-- ---- updated_at maintenance ------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---- Ownership helper for RLS ----------------------------------------------
-- Returns true if the current JWT user owns the given portfolio.
-- SECURITY DEFINER + locked search_path so RLS policies can call it cheaply
-- without granting direct select on portfolios in every policy.
create or replace function public.is_portfolio_owner(p_portfolio_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.portfolios p
    where p.id = p_portfolio_id
      and p.user_id = auth.uid()
      and p.deleted_at is null
  );
$$;

-- ---- Generic audit trigger -------------------------------------------------
-- Writes a row into audit_logs for every INSERT/UPDATE/DELETE on attached
-- tables. SECURITY DEFINER so it can insert into the append-only audit table
-- regardless of the caller's RLS. Only attach to tables exposing a uuid `id`.
create or replace function public.fn_audit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old      jsonb;
  v_new      jsonb;
  v_rec_id   text;
  v_headers  json;
begin
  if (tg_op = 'DELETE') then
    v_old    := to_jsonb(old);
    v_rec_id := old.id::text;
  elsif (tg_op = 'UPDATE') then
    v_old    := to_jsonb(old);
    v_new    := to_jsonb(new);
    v_rec_id := new.id::text;
  else
    v_new    := to_jsonb(new);
    v_rec_id := new.id::text;
  end if;

  -- Supabase exposes request context via GUCs; tolerate their absence.
  begin
    v_headers := current_setting('request.headers', true)::json;
  exception when others then
    v_headers := null;
  end;

  insert into public.audit_logs (
    actor_id, actor_role, action, table_name, record_id,
    old_data, new_data, ip_address, user_agent, request_id
  )
  values (
    auth.uid(),
    nullif(current_setting('request.jwt.claim.role', true), ''),
    lower(tg_op)::public.audit_action,
    tg_table_name,
    v_rec_id,
    v_old,
    v_new,
    nullif(v_headers ->> 'x-forwarded-for', '')::inet,
    v_headers ->> 'user-agent',
    nullif(v_headers ->> 'x-request-id', '')::uuid
  );

  if (tg_op = 'DELETE') then
    return old;
  end if;
  return new;
exception when others then
  -- Auditing must never break the business transaction; swallow & continue.
  if (tg_op = 'DELETE') then return old; else return new; end if;
end;
$$;
