-- =============================================================================
-- Mizan · 0006 · Row Level Security (RLS)
-- =============================================================================
-- Model:
--   * Every user-owned table: a user may touch only their own rows.
--   * Reference data (securities, market_prices): readable by any authenticated
--     user; writable only by service_role (which bypasses RLS).
--   * audit_logs: append-only; readable only via service_role / admin.
-- The `authenticated` and `anon` roles are Supabase defaults. service_role and
-- the table owner BYPASS RLS entirely — used by Edge Functions / backend jobs.
-- =============================================================================

-- Enable RLS everywhere (deny-by-default until a policy grants access).
alter table public.users              enable row level security;
alter table public.portfolios         enable row level security;
alter table public.holdings           enable row level security;
alter table public.transactions       enable row level security;
alter table public.dividends          enable row level security;
alter table public.goals              enable row level security;
alter table public.opportunity_scores enable row level security;
alter table public.mizan_scores       enable row level security;
alter table public.securities         enable row level security;
alter table public.market_prices      enable row level security;
alter table public.audit_logs         enable row level security;

-- Force RLS even for the table owner role (defense in depth).
alter table public.users              force row level security;
alter table public.portfolios         force row level security;
alter table public.holdings           force row level security;
alter table public.transactions       force row level security;
alter table public.dividends          force row level security;
alter table public.goals              force row level security;
alter table public.opportunity_scores force row level security;
alter table public.mizan_scores       force row level security;


-- ---- users -----------------------------------------------------------------
drop policy if exists users_select_self on public.users;
create policy users_select_self on public.users
  for select to authenticated using (id = auth.uid());

drop policy if exists users_update_self on public.users;
create policy users_update_self on public.users
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists users_insert_self on public.users;
create policy users_insert_self on public.users
  for insert to authenticated with check (id = auth.uid());


-- ---- portfolios ------------------------------------------------------------
drop policy if exists portfolios_all_owner on public.portfolios;
create policy portfolios_all_owner on public.portfolios
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());


-- ---- holdings / transactions / dividends / opportunity_scores / mizan_scores
-- All scoped through portfolio ownership via the SECURITY DEFINER helper.
do $$
declare t text;
begin
  foreach t in array array[
    'holdings','transactions','dividends','opportunity_scores','mizan_scores'
  ]
  loop
    execute format('drop policy if exists %I_all_owner on public.%I;', t, t);
    execute format(
      'create policy %I_all_owner on public.%I
         for all to authenticated
         using (public.is_portfolio_owner(portfolio_id))
         with check (public.is_portfolio_owner(portfolio_id));', t, t);
  end loop;
end $$;


-- ---- goals (user-scoped, with optional portfolio link check) ---------------
drop policy if exists goals_all_owner on public.goals;
create policy goals_all_owner on public.goals
  for all to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and (portfolio_id is null or public.is_portfolio_owner(portfolio_id))
  );


-- ---- securities (reference data: read-only for users) ----------------------
drop policy if exists securities_read_all on public.securities;
create policy securities_read_all on public.securities
  for select to authenticated using (true);
-- No insert/update/delete policy → only service_role may write.


-- ---- market_prices (reference data: read-only for users) -------------------
drop policy if exists market_prices_read_all on public.market_prices;
create policy market_prices_read_all on public.market_prices
  for select to authenticated using (true);
-- No write policy → only service_role / backend may write.


-- ---- audit_logs (append-only; no user read/write) --------------------------
-- The audit trigger runs SECURITY DEFINER and inserts as the table owner,
-- which bypasses RLS — so end users get NO direct access here.
-- Optional self-read: uncomment to let users see actions on their own data.
-- drop policy if exists audit_self_read on public.audit_logs;
-- create policy audit_self_read on public.audit_logs
--   for select to authenticated using (actor_id = auth.uid());
