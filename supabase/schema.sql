-- =============================================================================
-- Mizan — Consolidated Production Schema (single-file reference)
-- Platform: Supabase / PostgreSQL 15+
-- Domain:   Tadawul investment-allocation companion — SAR-first, Hijri-aware,
--           RTL Arabic, ADVICE-FREE (descriptive analysis of user inputs only).
--
-- This file mirrors the ordered migrations in supabase/migrations/*. Use the
-- migrations for the real pipeline; use this file as a readable reference or a
-- one-shot bootstrap (`psql -f supabase/schema.sql`).
--
-- Type policy:  Money numeric(20,4) | Qty numeric(20,6) | Ratio numeric(7,4)[0,1]
--               Score numeric(5,2)[0,100] | Currency char(3) ISO-4217 (def SAR)
-- =============================================================================

begin;

-- =========================== 1. EXTENSIONS & ENUMS ===========================
create extension if not exists "pgcrypto";
create extension if not exists "citext";
create extension if not exists "btree_gist";

do $$ begin create type public.app_language     as enum ('ar','en'); exception when duplicate_object then null; end $$;
do $$ begin create type public.calendar_pref    as enum ('hijri','gregorian'); exception when duplicate_object then null; end $$;
do $$ begin create type public.market_code      as enum ('tadawul','nomu','other'); exception when duplicate_object then null; end $$;
do $$ begin create type public.asset_class      as enum ('equity','etf','reit','sukuk','fund','cash','other'); exception when duplicate_object then null; end $$;
do $$ begin create type public.transaction_type as enum ('buy','sell','deposit','withdrawal','fee','dividend_cash','adjustment'); exception when duplicate_object then null; end $$;
do $$ begin create type public.goal_status      as enum ('active','achieved','paused','cancelled'); exception when duplicate_object then null; end $$;
do $$ begin create type public.mizan_band       as enum ('concentrated','moderate','balanced'); exception when duplicate_object then null; end $$;
do $$ begin create type public.audit_action     as enum ('insert','update','delete'); exception when duplicate_object then null; end $$;

-- =============================== 2. FUNCTIONS ================================
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end; $$;

create or replace function public.is_portfolio_owner(p_portfolio_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.portfolios p
    where p.id = p_portfolio_id and p.user_id = auth.uid() and p.deleted_at is null
  );
$$;

create or replace function public.fn_audit()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_old jsonb; v_new jsonb; v_rec_id text; v_headers json;
begin
  if (tg_op = 'DELETE') then v_old := to_jsonb(old); v_rec_id := old.id::text;
  elsif (tg_op = 'UPDATE') then v_old := to_jsonb(old); v_new := to_jsonb(new); v_rec_id := new.id::text;
  else v_new := to_jsonb(new); v_rec_id := new.id::text; end if;

  begin v_headers := current_setting('request.headers', true)::json;
  exception when others then v_headers := null; end;

  insert into public.audit_logs (
    actor_id, actor_role, action, table_name, record_id,
    old_data, new_data, ip_address, user_agent, request_id)
  values (
    auth.uid(),
    nullif(current_setting('request.jwt.claim.role', true), ''),
    lower(tg_op)::public.audit_action, tg_table_name, v_rec_id,
    v_old, v_new,
    nullif(v_headers ->> 'x-forwarded-for', '')::inet,
    v_headers ->> 'user-agent',
    nullif(v_headers ->> 'x-request-id', '')::uuid);

  if (tg_op = 'DELETE') then return old; else return new; end if;
exception when others then
  if (tg_op = 'DELETE') then return old; else return new; end if;
end; $$;

create or replace function public.handle_new_auth_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.users (id, email, full_name)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name'))
  on conflict (id) do nothing;
  return new;
end; $$;

-- ================================ 3. TABLES =================================

-- securities — instrument master (reference data)
create table if not exists public.securities (
  id          uuid primary key default gen_random_uuid(),
  symbol      text not null,
  isin        char(12),
  name_en     text not null,
  name_ar     text not null,
  market      public.market_code not null default 'tadawul',
  asset_class public.asset_class not null default 'equity',
  sector_en   text,
  sector_ar   text,
  currency    char(3) not null default 'SAR',
  lot_size    integer not null default 1 check (lot_size >= 1),
  is_active   boolean not null default true,
  metadata    jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint securities_symbol_market_key unique (symbol, market),
  constraint securities_isin_key          unique (isin),
  constraint securities_currency_chk      check (currency ~ '^[A-Z]{3}$')
);
create index if not exists idx_securities_symbol on public.securities (symbol);
create index if not exists idx_securities_active  on public.securities (is_active) where is_active;
create index if not exists idx_securities_sector  on public.securities (sector_en);

-- users — public profile (1:1 with auth.users)
create table if not exists public.users (
  id                     uuid primary key references auth.users (id) on delete cascade,
  email                  citext,
  full_name              text,
  display_name           text,
  preferred_language     public.app_language  not null default 'ar',
  preferred_calendar     public.calendar_pref not null default 'hijri',
  base_currency          char(3)  not null default 'SAR',
  country_code           char(2)  not null default 'SA',
  timezone               text     not null default 'Asia/Riyadh',
  onboarding_completed   boolean  not null default false,
  disclaimer_accepted_at timestamptz,
  marketing_opt_in       boolean  not null default false,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  deleted_at             timestamptz,
  constraint users_email_key    unique (email),
  constraint users_base_ccy_chk check (base_currency ~ '^[A-Z]{3}$'),
  constraint users_country_chk  check (country_code ~ '^[A-Z]{2}$')
);
create index if not exists idx_users_email on public.users (email) where email is not null;

-- portfolios
create table if not exists public.portfolios (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references public.users (id) on delete cascade,
  name              text not null,
  description       text,
  base_currency     char(3) not null default 'SAR',
  is_primary        boolean not null default false,
  target_allocation jsonb not null default '{}'::jsonb,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz,
  constraint portfolios_base_ccy_chk check (base_currency ~ '^[A-Z]{3}$'),
  constraint portfolios_name_len_chk check (char_length(name) between 1 and 120)
);
create index if not exists idx_portfolios_user on public.portfolios (user_id);
create unique index if not exists uq_portfolios_one_primary
  on public.portfolios (user_id) where is_primary and deleted_at is null;
create unique index if not exists uq_portfolios_user_name
  on public.portfolios (user_id, lower(name)) where deleted_at is null;

-- holdings — current aggregate position (materialized projection of transactions)
create table if not exists public.holdings (
  id                  uuid primary key default gen_random_uuid(),
  portfolio_id        uuid not null references public.portfolios (id) on delete cascade,
  security_id         uuid not null references public.securities (id) on delete restrict,
  quantity            numeric(20,6) not null default 0 check (quantity >= 0),
  average_cost        numeric(18,4) not null default 0 check (average_cost >= 0),
  cost_basis          numeric(24,4) generated always as (quantity * average_cost) stored,
  realized_pnl        numeric(20,4) not null default 0,
  currency            char(3) not null default 'SAR',
  opened_at           timestamptz,
  last_transaction_at timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint holdings_unique_position unique (portfolio_id, security_id),
  constraint holdings_currency_chk    check (currency ~ '^[A-Z]{3}$')
);
create index if not exists idx_holdings_portfolio on public.holdings (portfolio_id);
create index if not exists idx_holdings_security  on public.holdings (security_id);

-- transactions — ledger of trades & cash movements
create table if not exists public.transactions (
  id              uuid primary key default gen_random_uuid(),
  portfolio_id    uuid not null references public.portfolios (id) on delete cascade,
  security_id     uuid references public.securities (id) on delete restrict,
  type            public.transaction_type not null,
  trade_date      date not null,
  settlement_date date,
  quantity        numeric(20,6) check (quantity is null or quantity >= 0),
  price           numeric(18,4) check (price is null or price >= 0),
  gross_amount    numeric(20,4),
  fees            numeric(18,4) not null default 0 check (fees >= 0),
  net_amount      numeric(20,4) not null,
  currency        char(3) not null default 'SAR',
  fx_rate         numeric(18,8) not null default 1 check (fx_rate > 0),
  notes           text,
  external_ref    text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz,
  constraint transactions_currency_chk check (currency ~ '^[A-Z]{3}$'),
  constraint transactions_settle_chk   check (settlement_date is null or settlement_date >= trade_date),
  constraint transactions_leg_chk check (
    (type in ('buy','sell','adjustment') and security_id is not null and quantity is not null)
    or (type in ('deposit','withdrawal','fee','dividend_cash') and quantity is null))
);
create index if not exists idx_tx_portfolio_date on public.transactions (portfolio_id, trade_date desc);
create index if not exists idx_tx_security        on public.transactions (security_id);
create index if not exists idx_tx_type            on public.transactions (type);
create unique index if not exists uq_tx_external_ref
  on public.transactions (portfolio_id, external_ref) where external_ref is not null;

-- dividends
create table if not exists public.dividends (
  id                   uuid primary key default gen_random_uuid(),
  portfolio_id         uuid not null references public.portfolios (id) on delete cascade,
  security_id          uuid not null references public.securities (id) on delete restrict,
  transaction_id       uuid references public.transactions (id) on delete set null,
  ex_date              date,
  record_date          date,
  pay_date             date not null,
  amount_per_share     numeric(18,6) check (amount_per_share is null or amount_per_share >= 0),
  shares_at_record     numeric(20,6) check (shares_at_record is null or shares_at_record >= 0),
  gross_amount         numeric(20,4) not null check (gross_amount >= 0),
  withholding_tax      numeric(18,4) not null default 0 check (withholding_tax >= 0),
  net_amount           numeric(20,4) not null check (net_amount >= 0),
  currency             char(3) not null default 'SAR',
  purification_flagged boolean not null default false,
  purification_amount  numeric(18,4) check (purification_amount is null or purification_amount >= 0),
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  constraint dividends_currency_chk check (currency ~ '^[A-Z]{3}$'),
  constraint dividends_dates_chk    check (record_date is null or ex_date is null or record_date >= ex_date)
);
create index if not exists idx_div_portfolio_pay on public.dividends (portfolio_id, pay_date desc);
create index if not exists idx_div_security      on public.dividends (security_id);

-- goals
create table if not exists public.goals (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references public.users (id) on delete cascade,
  portfolio_id   uuid references public.portfolios (id) on delete set null,
  name           text not null,
  description    text,
  target_amount  numeric(20,4) not null check (target_amount > 0),
  current_amount numeric(20,4) not null default 0 check (current_amount >= 0),
  currency       char(3) not null default 'SAR',
  target_date    date,
  status         public.goal_status not null default 'active',
  priority       smallint not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz,
  constraint goals_currency_chk check (currency ~ '^[A-Z]{3}$'),
  constraint goals_name_len_chk check (char_length(name) between 1 and 120)
);
create index if not exists idx_goals_user      on public.goals (user_id);
create index if not exists idx_goals_portfolio on public.goals (portfolio_id);
create index if not exists idx_goals_status    on public.goals (status);

-- opportunity_scores — Opportunity Engine output (one row per candidate per run)
create table if not exists public.opportunity_scores (
  id                      uuid primary key default gen_random_uuid(),
  portfolio_id            uuid not null references public.portfolios (id) on delete cascade,
  security_id             uuid not null references public.securities (id) on delete restrict,
  session_id              uuid not null,
  amount                  numeric(20,4) not null check (amount > 0),
  currency                char(3) not null default 'SAR',
  current_weight          numeric(7,4) check (current_weight between 0 and 1),
  projected_weight        numeric(7,4) check (projected_weight between 0 and 1),
  current_avg_cost        numeric(18,4),
  projected_avg_cost      numeric(18,4),
  current_concentration   numeric(7,4) check (current_concentration between 0 and 1),
  projected_concentration numeric(7,4) check (projected_concentration between 0 and 1),
  mizan_score_before      numeric(5,2) check (mizan_score_before between 0 and 100),
  mizan_score_after       numeric(5,2) check (mizan_score_after between 0 and 100),
  opportunity_impact      numeric(5,2) not null check (opportunity_impact between 0 and 100),
  rank                    smallint check (rank >= 1),
  rationale_en            text,
  rationale_ar            text,
  inputs                  jsonb not null default '{}'::jsonb,
  computed_at             timestamptz not null default now(),
  created_at              timestamptz not null default now(),
  constraint opp_currency_chk     check (currency ~ '^[A-Z]{3}$'),
  constraint opp_unique_candidate unique (session_id, security_id)
);
create index if not exists idx_opp_portfolio_session on public.opportunity_scores (portfolio_id, session_id);
create index if not exists idx_opp_session_rank      on public.opportunity_scores (session_id, rank);
create index if not exists idx_opp_computed_at       on public.opportunity_scores (computed_at desc);

-- mizan_scores — score history
-- MizanScore = 0.35·Diversification + 0.30·ConcentrationControl + 0.20·BalanceVsTarget + 0.15·CostHealth
create table if not exists public.mizan_scores (
  id                    uuid primary key default gen_random_uuid(),
  portfolio_id          uuid not null references public.portfolios (id) on delete cascade,
  score                 numeric(5,2) not null check (score between 0 and 100),
  band                  public.mizan_band not null,
  diversification       numeric(5,2) check (diversification between 0 and 100),
  concentration_control numeric(5,2) check (concentration_control between 0 and 100),
  balance_vs_target     numeric(5,2) check (balance_vs_target between 0 and 100),
  cost_health           numeric(5,2) check (cost_health between 0 and 100),
  weights               jsonb not null default '{"diversification":0.35,"concentration_control":0.30,"balance_vs_target":0.20,"cost_health":0.15}'::jsonb,
  methodology_version   text not null default 'v1',
  holdings_snapshot     jsonb,
  computed_at           timestamptz not null default now(),
  created_at            timestamptz not null default now()
);
create index if not exists idx_mizan_portfolio_time on public.mizan_scores (portfolio_id, computed_at desc);

-- market_prices — daily OHLCV (range-partitioned by year)
create table if not exists public.market_prices (
  security_id    uuid not null references public.securities (id) on delete restrict,
  price_date     date not null,
  open           numeric(18,4) check (open is null or open >= 0),
  high           numeric(18,4) check (high is null or high >= 0),
  low            numeric(18,4) check (low  is null or low  >= 0),
  close          numeric(18,4) not null check (close >= 0),
  previous_close numeric(18,4) check (previous_close is null or previous_close >= 0),
  adj_close      numeric(18,4) check (adj_close is null or adj_close >= 0),
  volume         bigint check (volume is null or volume >= 0),
  currency       char(3) not null default 'SAR',
  source         text,
  created_at     timestamptz not null default now(),
  constraint market_prices_pk primary key (security_id, price_date),
  constraint market_prices_currency_chk check (currency ~ '^[A-Z]{3}$')
) partition by range (price_date);
create table if not exists public.market_prices_2025 partition of public.market_prices for values from ('2025-01-01') to ('2026-01-01');
create table if not exists public.market_prices_2026 partition of public.market_prices for values from ('2026-01-01') to ('2027-01-01');
create table if not exists public.market_prices_2027 partition of public.market_prices for values from ('2027-01-01') to ('2028-01-01');
create table if not exists public.market_prices_default partition of public.market_prices default;
create index if not exists idx_prices_date on public.market_prices (price_date);

-- audit_logs — append-only (range-partitioned by year)
create table if not exists public.audit_logs (
  id          bigint generated always as identity,
  occurred_at timestamptz not null default now(),
  actor_id    uuid,
  actor_role  text,
  action      public.audit_action not null,
  table_name  text not null,
  record_id   text not null,
  old_data    jsonb,
  new_data    jsonb,
  ip_address  inet,
  user_agent  text,
  request_id  uuid,
  constraint audit_logs_pk primary key (id, occurred_at)
) partition by range (occurred_at);
create table if not exists public.audit_logs_2026 partition of public.audit_logs for values from ('2026-01-01') to ('2027-01-01');
create table if not exists public.audit_logs_2027 partition of public.audit_logs for values from ('2027-01-01') to ('2028-01-01');
create table if not exists public.audit_logs_default partition of public.audit_logs default;
create index if not exists idx_audit_table_record on public.audit_logs (table_name, record_id);
create index if not exists idx_audit_actor        on public.audit_logs (actor_id);
create index if not exists idx_audit_occurred      on public.audit_logs (occurred_at desc);

-- =============================== 4. TRIGGERS ================================
do $$ declare t text; begin
  foreach t in array array['securities','users','portfolios','holdings','transactions','dividends','goals'] loop
    execute format('drop trigger if exists trg_set_updated_at on public.%I;', t);
    execute format('create trigger trg_set_updated_at before update on public.%I for each row execute function public.set_updated_at();', t);
  end loop;
end $$;

do $$ declare t text; begin
  foreach t in array array['users','portfolios','holdings','transactions','dividends','goals'] loop
    execute format('drop trigger if exists trg_audit on public.%I;', t);
    execute format('create trigger trg_audit after insert or update or delete on public.%I for each row execute function public.fn_audit();', t);
  end loop;
end $$;

drop trigger if exists trg_on_auth_user_created on auth.users;
create trigger trg_on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_auth_user();

-- ================================ 5. VIEWS ==================================
create or replace view public.latest_prices with (security_invoker = on) as
select distinct on (mp.security_id)
       mp.security_id, mp.price_date, mp.close, mp.previous_close, mp.currency
from public.market_prices mp
order by mp.security_id, mp.price_date desc;

create or replace view public.holding_valuations with (security_invoker = on) as
select h.id as holding_id, h.portfolio_id, h.security_id, s.symbol, s.name_en, s.name_ar, s.sector_en,
       h.quantity, h.average_cost, h.cost_basis, lp.close as last_price,
       (h.quantity * lp.close) as market_value,
       (h.quantity * lp.close) - h.cost_basis as unrealized_pnl,
       h.currency, lp.price_date as priced_on
from public.holdings h
join public.securities s on s.id = h.security_id
left join public.latest_prices lp on lp.security_id = h.security_id;

create or replace view public.portfolio_summary with (security_invoker = on) as
select p.id as portfolio_id, p.user_id, p.name, p.base_currency,
       coalesce(sum(hv.market_value), 0)   as total_market_value,
       coalesce(sum(hv.cost_basis), 0)     as total_cost_basis,
       coalesce(sum(hv.unrealized_pnl), 0) as total_unrealized_pnl,
       count(hv.holding_id)                as positions,
       ms.score as latest_mizan_score, ms.band as latest_mizan_band, ms.computed_at as mizan_computed_at
from public.portfolios p
left join public.holding_valuations hv on hv.portfolio_id = p.id
left join lateral (
  select score, band, computed_at from public.mizan_scores m
  where m.portfolio_id = p.id order by m.computed_at desc limit 1) ms on true
where p.deleted_at is null
group by p.id, p.user_id, p.name, p.base_currency, ms.score, ms.band, ms.computed_at;

-- ============================= 6. ROW LEVEL SECURITY ========================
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

alter table public.users              force row level security;
alter table public.portfolios         force row level security;
alter table public.holdings           force row level security;
alter table public.transactions       force row level security;
alter table public.dividends          force row level security;
alter table public.goals              force row level security;
alter table public.opportunity_scores force row level security;
alter table public.mizan_scores       force row level security;

drop policy if exists users_select_self on public.users;
create policy users_select_self on public.users for select to authenticated using (id = auth.uid());
drop policy if exists users_update_self on public.users;
create policy users_update_self on public.users for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
drop policy if exists users_insert_self on public.users;
create policy users_insert_self on public.users for insert to authenticated with check (id = auth.uid());

drop policy if exists portfolios_all_owner on public.portfolios;
create policy portfolios_all_owner on public.portfolios for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

do $$ declare t text; begin
  foreach t in array array['holdings','transactions','dividends','opportunity_scores','mizan_scores'] loop
    execute format('drop policy if exists %I_all_owner on public.%I;', t, t);
    execute format('create policy %I_all_owner on public.%I for all to authenticated
      using (public.is_portfolio_owner(portfolio_id)) with check (public.is_portfolio_owner(portfolio_id));', t, t);
  end loop;
end $$;

drop policy if exists goals_all_owner on public.goals;
create policy goals_all_owner on public.goals for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid() and (portfolio_id is null or public.is_portfolio_owner(portfolio_id)));

drop policy if exists securities_read_all on public.securities;
create policy securities_read_all on public.securities for select to authenticated using (true);

drop policy if exists market_prices_read_all on public.market_prices;
create policy market_prices_read_all on public.market_prices for select to authenticated using (true);

-- audit_logs: no user policy → reachable only via service_role / SECURITY DEFINER trigger.

commit;
