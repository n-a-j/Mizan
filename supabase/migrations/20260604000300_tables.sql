-- =============================================================================
-- Mizan · 0003 · Core Tables, Constraints, Foreign Keys & Indexes
-- =============================================================================
-- Money policy:   numeric(20,4)  (never float/double for monetary values)
-- Quantity policy: numeric(20,6)  (fractional shares / ETF units)
-- Ratio policy:    numeric(7,4)   constrained to [0,1]
-- Score policy:    numeric(5,2)   constrained to [0,100]
-- Default currency: SAR (Tadawul-first). char(3) ISO-4217.
-- =============================================================================


-- =============================================================================
-- securities  — instrument master (reference data; not user-owned)
-- Added beyond the 10 requested tables: a securities master removes ticker
-- duplication and gives every position/price/score a stable FK target.
-- =============================================================================
create table if not exists public.securities (
  id            uuid primary key default gen_random_uuid(),
  symbol        text         not null,                 -- Tadawul ticker, e.g. '2222'
  isin          char(12),                              -- e.g. 'SA0007879485'
  name_en       text         not null,
  name_ar       text         not null,
  market        public.market_code not null default 'tadawul',
  asset_class   public.asset_class not null default 'equity',
  sector_en     text,
  sector_ar     text,
  currency      char(3)      not null default 'SAR',
  lot_size      integer      not null default 1 check (lot_size >= 1),
  is_active     boolean      not null default true,
  metadata      jsonb        not null default '{}'::jsonb,
  created_at    timestamptz  not null default now(),
  updated_at    timestamptz  not null default now(),

  constraint securities_symbol_market_key unique (symbol, market),
  constraint securities_isin_key          unique (isin),
  constraint securities_currency_chk      check (currency ~ '^[A-Z]{3}$')
);
create index if not exists idx_securities_symbol  on public.securities (symbol);
create index if not exists idx_securities_active   on public.securities (is_active) where is_active;
create index if not exists idx_securities_sector   on public.securities (sector_en);


-- =============================================================================
-- users  — public profile, 1:1 with auth.users (Supabase Auth)
-- =============================================================================
create table if not exists public.users (
  id                          uuid primary key
                                references auth.users (id) on delete cascade,
  email                       citext,
  full_name                   text,
  display_name                text,
  preferred_language          public.app_language  not null default 'ar',
  preferred_calendar          public.calendar_pref not null default 'hijri',
  base_currency               char(3)              not null default 'SAR',
  country_code                char(2)              not null default 'SA',
  timezone                    text                 not null default 'Asia/Riyadh',
  onboarding_completed        boolean              not null default false,
  disclaimer_accepted_at      timestamptz,                 -- "advice-free" acknowledgement
  marketing_opt_in            boolean              not null default false,
  created_at                  timestamptz          not null default now(),
  updated_at                  timestamptz          not null default now(),
  deleted_at                  timestamptz,                 -- soft delete

  constraint users_email_key       unique (email),
  constraint users_base_ccy_chk    check (base_currency ~ '^[A-Z]{3}$'),
  constraint users_country_chk     check (country_code ~ '^[A-Z]{2}$')
);
create index if not exists idx_users_email on public.users (email) where email is not null;


-- =============================================================================
-- portfolios  — a user owns one or more portfolios
-- =============================================================================
create table if not exists public.portfolios (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid        not null references public.users (id) on delete cascade,
  name                text        not null,
  description         text,
  base_currency       char(3)     not null default 'SAR',
  is_primary          boolean     not null default false,
  -- Target weights for the Mizan Score "BalanceVsTarget" sub-score, e.g.
  -- {"by_sector": {"Energy": 0.30, "Banks": 0.25}, "by_asset_class": {...}}
  target_allocation   jsonb       not null default '{}'::jsonb,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  deleted_at          timestamptz,

  constraint portfolios_base_ccy_chk check (base_currency ~ '^[A-Z]{3}$'),
  constraint portfolios_name_len_chk check (char_length(name) between 1 and 120)
);
create index if not exists idx_portfolios_user on public.portfolios (user_id);
-- One primary portfolio per user (partial unique).
create unique index if not exists uq_portfolios_one_primary
  on public.portfolios (user_id) where is_primary and deleted_at is null;
-- Unique active name per user.
create unique index if not exists uq_portfolios_user_name
  on public.portfolios (user_id, lower(name)) where deleted_at is null;


-- =============================================================================
-- holdings  — current aggregate position per (portfolio, security)
-- Materialized projection of transactions for fast reads & Opportunity Engine.
-- =============================================================================
create table if not exists public.holdings (
  id                  uuid primary key default gen_random_uuid(),
  portfolio_id        uuid        not null references public.portfolios (id) on delete cascade,
  security_id         uuid        not null references public.securities (id) on delete restrict,
  quantity            numeric(20,6) not null default 0 check (quantity >= 0),
  average_cost        numeric(18,4) not null default 0 check (average_cost >= 0),
  cost_basis          numeric(24,4) generated always as (quantity * average_cost) stored,
  realized_pnl        numeric(20,4) not null default 0,
  currency            char(3)     not null default 'SAR',
  opened_at           timestamptz,
  last_transaction_at timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),

  constraint holdings_unique_position unique (portfolio_id, security_id),
  constraint holdings_currency_chk    check (currency ~ '^[A-Z]{3}$')
);
create index if not exists idx_holdings_portfolio on public.holdings (portfolio_id);
create index if not exists idx_holdings_security  on public.holdings (security_id);


-- =============================================================================
-- transactions  — immutable-ish ledger of trades & cash movements
-- =============================================================================
create table if not exists public.transactions (
  id                uuid primary key default gen_random_uuid(),
  portfolio_id      uuid        not null references public.portfolios (id) on delete cascade,
  security_id       uuid        references public.securities (id) on delete restrict,
  type              public.transaction_type not null,
  trade_date        date        not null,
  settlement_date   date,
  quantity          numeric(20,6) check (quantity is null or quantity >= 0),
  price             numeric(18,4) check (price is null or price >= 0),
  gross_amount      numeric(20,4),
  fees              numeric(18,4) not null default 0 check (fees >= 0),
  net_amount        numeric(20,4) not null,
  currency          char(3)     not null default 'SAR',
  fx_rate           numeric(18,8) not null default 1 check (fx_rate > 0),
  notes             text,
  external_ref      text,                              -- broker reference (idempotent import)
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz,

  constraint transactions_currency_chk check (currency ~ '^[A-Z]{3}$'),
  constraint transactions_settle_chk   check (settlement_date is null or settlement_date >= trade_date),
  -- Security legs require a security + quantity; cash legs must not carry them.
  constraint transactions_leg_chk check (
    (type in ('buy','sell','adjustment') and security_id is not null and quantity is not null)
    or
    (type in ('deposit','withdrawal','fee','dividend_cash') and quantity is null)
  )
);
create index if not exists idx_tx_portfolio_date on public.transactions (portfolio_id, trade_date desc);
create index if not exists idx_tx_security        on public.transactions (security_id);
create index if not exists idx_tx_type            on public.transactions (type);
-- Idempotent broker imports: external_ref unique per portfolio when present.
create unique index if not exists uq_tx_external_ref
  on public.transactions (portfolio_id, external_ref) where external_ref is not null;


-- =============================================================================
-- dividends  — dividend events received per (portfolio, security)
-- =============================================================================
create table if not exists public.dividends (
  id                  uuid primary key default gen_random_uuid(),
  portfolio_id        uuid        not null references public.portfolios (id) on delete cascade,
  security_id         uuid        not null references public.securities (id) on delete restrict,
  transaction_id      uuid        references public.transactions (id) on delete set null,
  ex_date             date,
  record_date         date,
  pay_date            date        not null,
  amount_per_share    numeric(18,6) check (amount_per_share is null or amount_per_share >= 0),
  shares_at_record    numeric(20,6) check (shares_at_record is null or shares_at_record >= 0),
  gross_amount        numeric(20,4) not null check (gross_amount >= 0),
  withholding_tax     numeric(18,4) not null default 0 check (withholding_tax >= 0),
  net_amount          numeric(20,4) not null check (net_amount >= 0),
  currency            char(3)     not null default 'SAR',
  -- Informational Shariah purification note only (advice-free; never tax/Zakat advice).
  purification_flagged boolean    not null default false,
  purification_amount  numeric(18,4) check (purification_amount is null or purification_amount >= 0),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),

  constraint dividends_currency_chk check (currency ~ '^[A-Z]{3}$'),
  constraint dividends_dates_chk    check (record_date is null or ex_date is null or record_date >= ex_date)
);
create index if not exists idx_div_portfolio_pay on public.dividends (portfolio_id, pay_date desc);
create index if not exists idx_div_security      on public.dividends (security_id);


-- =============================================================================
-- goals  — user savings/allocation goals (user-level, optionally portfolio-scoped)
-- =============================================================================
create table if not exists public.goals (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid        not null references public.users (id) on delete cascade,
  portfolio_id    uuid        references public.portfolios (id) on delete set null,
  name            text        not null,
  description     text,
  target_amount   numeric(20,4) not null check (target_amount > 0),
  current_amount  numeric(20,4) not null default 0 check (current_amount >= 0),
  currency        char(3)     not null default 'SAR',
  target_date     date,
  status          public.goal_status not null default 'active',
  priority        smallint    not null default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz,

  constraint goals_currency_chk check (currency ~ '^[A-Z]{3}$'),
  constraint goals_name_len_chk check (char_length(name) between 1 and 120)
);
create index if not exists idx_goals_user      on public.goals (user_id);
create index if not exists idx_goals_portfolio on public.goals (portfolio_id);
create index if not exists idx_goals_status    on public.goals (status);


-- =============================================================================
-- opportunity_scores  — Opportunity Engine output (one row per candidate per run)
-- Strictly an analysis of the user's own inputs; never a recommendation.
-- =============================================================================
create table if not exists public.opportunity_scores (
  id                     uuid primary key default gen_random_uuid(),
  portfolio_id           uuid        not null references public.portfolios (id) on delete cascade,
  security_id            uuid        not null references public.securities (id) on delete restrict,
  session_id             uuid        not null,          -- groups candidates of one engine run
  amount                 numeric(20,4) not null check (amount > 0),
  currency               char(3)     not null default 'SAR',
  current_weight         numeric(7,4) check (current_weight between 0 and 1),
  projected_weight       numeric(7,4) check (projected_weight between 0 and 1),
  current_avg_cost       numeric(18,4),
  projected_avg_cost     numeric(18,4),
  current_concentration  numeric(7,4) check (current_concentration between 0 and 1),
  projected_concentration numeric(7,4) check (projected_concentration between 0 and 1),
  mizan_score_before     numeric(5,2) check (mizan_score_before between 0 and 100),
  mizan_score_after      numeric(5,2) check (mizan_score_after between 0 and 100),
  opportunity_impact     numeric(5,2) not null check (opportunity_impact between 0 and 100),
  rank                   smallint    check (rank >= 1),
  rationale_en           text,
  rationale_ar           text,
  inputs                 jsonb       not null default '{}'::jsonb,  -- price used, assumptions snapshot
  computed_at            timestamptz not null default now(),
  created_at             timestamptz not null default now(),

  constraint opp_currency_chk    check (currency ~ '^[A-Z]{3}$'),
  constraint opp_unique_candidate unique (session_id, security_id)
);
create index if not exists idx_opp_portfolio_session on public.opportunity_scores (portfolio_id, session_id);
create index if not exists idx_opp_session_rank      on public.opportunity_scores (session_id, rank);
create index if not exists idx_opp_computed_at       on public.opportunity_scores (computed_at desc);


-- =============================================================================
-- mizan_scores  — time-stamped history of computed Mizan Scores per portfolio
-- MizanScore = 0.35·Diversification + 0.30·ConcentrationControl
--            + 0.20·BalanceVsTarget + 0.15·CostHealth
-- =============================================================================
create table if not exists public.mizan_scores (
  id                    uuid primary key default gen_random_uuid(),
  portfolio_id          uuid        not null references public.portfolios (id) on delete cascade,
  score                 numeric(5,2) not null check (score between 0 and 100),
  band                  public.mizan_band not null,
  diversification       numeric(5,2) check (diversification between 0 and 100),
  concentration_control numeric(5,2) check (concentration_control between 0 and 100),
  balance_vs_target     numeric(5,2) check (balance_vs_target between 0 and 100),
  cost_health           numeric(5,2) check (cost_health between 0 and 100),
  -- Weights actually applied, persisted for auditability across methodology changes.
  weights               jsonb       not null
                          default '{"diversification":0.35,"concentration_control":0.30,"balance_vs_target":0.20,"cost_health":0.15}'::jsonb,
  methodology_version   text        not null default 'v1',
  holdings_snapshot     jsonb,                          -- optional positions snapshot used
  computed_at           timestamptz not null default now(),
  created_at            timestamptz not null default now()
);
create index if not exists idx_mizan_portfolio_time on public.mizan_scores (portfolio_id, computed_at desc);


-- =============================================================================
-- market_prices  — daily OHLCV time-series (reference data, range-partitioned)
-- Partitioned by price_date so old years can be detached/archived cheaply.
-- =============================================================================
create table if not exists public.market_prices (
  security_id     uuid        not null references public.securities (id) on delete restrict,
  price_date      date        not null,
  open            numeric(18,4) check (open is null or open >= 0),
  high            numeric(18,4) check (high is null or high >= 0),
  low             numeric(18,4) check (low  is null or low  >= 0),
  close           numeric(18,4) not null check (close >= 0),
  previous_close  numeric(18,4) check (previous_close is null or previous_close >= 0),
  adj_close       numeric(18,4) check (adj_close is null or adj_close >= 0),
  volume          bigint      check (volume is null or volume >= 0),
  currency        char(3)     not null default 'SAR',
  source          text,                                 -- data vendor identifier
  created_at      timestamptz not null default now(),

  constraint market_prices_pk primary key (security_id, price_date),
  constraint market_prices_currency_chk check (currency ~ '^[A-Z]{3}$')
) partition by range (price_date);

-- Yearly partitions (extend in future migrations / via a scheduled job).
create table if not exists public.market_prices_2025
  partition of public.market_prices for values from ('2025-01-01') to ('2026-01-01');
create table if not exists public.market_prices_2026
  partition of public.market_prices for values from ('2026-01-01') to ('2027-01-01');
create table if not exists public.market_prices_2027
  partition of public.market_prices for values from ('2027-01-01') to ('2028-01-01');
-- Catch-all so inserts never fail on an unprovisioned year.
create table if not exists public.market_prices_default
  partition of public.market_prices default;

create index if not exists idx_prices_date on public.market_prices (price_date);


-- =============================================================================
-- audit_logs  — append-only audit trail (range-partitioned by month)
-- =============================================================================
create table if not exists public.audit_logs (
  id           bigint generated always as identity,
  occurred_at  timestamptz not null default now(),
  actor_id     uuid,                                    -- auth.uid() (null = system/service)
  actor_role   text,
  action       public.audit_action not null,
  table_name   text        not null,
  record_id    text        not null,
  old_data     jsonb,
  new_data     jsonb,
  ip_address   inet,
  user_agent   text,
  request_id   uuid,

  constraint audit_logs_pk primary key (id, occurred_at)
) partition by range (occurred_at);

create table if not exists public.audit_logs_2026
  partition of public.audit_logs for values from ('2026-01-01') to ('2027-01-01');
create table if not exists public.audit_logs_2027
  partition of public.audit_logs for values from ('2027-01-01') to ('2028-01-01');
create table if not exists public.audit_logs_default
  partition of public.audit_logs default;

create index if not exists idx_audit_table_record on public.audit_logs (table_name, record_id);
create index if not exists idx_audit_actor        on public.audit_logs (actor_id);
create index if not exists idx_audit_occurred      on public.audit_logs (occurred_at desc);
