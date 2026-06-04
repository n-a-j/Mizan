# Mizan — Production Database Design

**Platform:** Supabase · PostgreSQL 15+
**Domain:** Tadawul (Saudi) investment-allocation companion — SAR-first, Hijri/Gregorian aware, RTL Arabic, **advice-free** (descriptive analysis of the user's own inputs only).

> All migrations live in [`supabase/migrations/`](../supabase/migrations) and run top-to-bottom by filename. The schema is SQL-ready as written.

---

## 1. Entity-Relationship Diagram (ERD)

```mermaid
erDiagram
    auth_users    ||--|| users              : "1:1 (Supabase Auth)"
    users         ||--o{ portfolios          : owns
    users         ||--o{ goals               : sets
    portfolios    ||--o{ holdings            : contains
    portfolios    ||--o{ transactions        : records
    portfolios    ||--o{ dividends           : receives
    portfolios    ||--o{ opportunity_scores  : analyzes
    portfolios    ||--o{ mizan_scores        : scores
    portfolios    |o--o{ goals               : "may scope"
    securities    ||--o{ holdings            : "held as"
    securities    ||--o{ transactions        : "traded"
    securities    ||--o{ dividends           : "pays"
    securities    ||--o{ opportunity_scores  : "candidate"
    securities    ||--o{ market_prices       : "priced by"
    transactions  |o--o{ dividends           : "cash leg"

    auth_users {
        uuid id PK
        text email
    }
    users {
        uuid id PK_FK
        citext email UK
        app_language preferred_language
        calendar_pref preferred_calendar
        char base_currency
        timestamptz deleted_at
    }
    securities {
        uuid id PK
        text symbol
        char isin UK
        text name_ar
        market_code market
        asset_class asset_class
        text sector_ar
    }
    portfolios {
        uuid id PK
        uuid user_id FK
        text name
        boolean is_primary
        jsonb target_allocation
    }
    holdings {
        uuid id PK
        uuid portfolio_id FK
        uuid security_id FK
        numeric quantity
        numeric average_cost
        numeric cost_basis "generated"
    }
    transactions {
        uuid id PK
        uuid portfolio_id FK
        uuid security_id FK
        transaction_type type
        date trade_date
        numeric net_amount
        text external_ref
    }
    dividends {
        uuid id PK
        uuid portfolio_id FK
        uuid security_id FK
        uuid transaction_id FK
        date pay_date
        numeric net_amount
        boolean purification_flagged
    }
    goals {
        uuid id PK
        uuid user_id FK
        uuid portfolio_id FK
        numeric target_amount
        goal_status status
    }
    opportunity_scores {
        uuid id PK
        uuid portfolio_id FK
        uuid security_id FK
        uuid session_id
        numeric amount
        numeric opportunity_impact
        smallint rank
    }
    mizan_scores {
        uuid id PK
        uuid portfolio_id FK
        numeric score
        mizan_band band
        jsonb weights
    }
    market_prices {
        uuid security_id PK_FK
        date price_date PK
        numeric close
        bigint volume
    }
    audit_logs {
        bigint id PK
        timestamptz occurred_at PK
        uuid actor_id
        audit_action action
        text table_name
        jsonb old_data
        jsonb new_data
    }
```

**Cardinality summary**

| Relationship | Type | On delete |
|---|---|---|
| `auth.users` → `users` | 1:1 | cascade |
| `users` → `portfolios` | 1:N | cascade |
| `users` → `goals` | 1:N | cascade |
| `portfolios` → `holdings` / `transactions` / `dividends` / `opportunity_scores` / `mizan_scores` | 1:N | cascade |
| `securities` → positions/prices/scores | 1:N | **restrict** (protect reference data) |
| `transactions` → `dividends` | 1:N (optional) | set null |

---

## 2. Data Dictionary

Conventions — **Money:** `numeric(20,4)` · **Quantity:** `numeric(20,6)` · **Ratio [0,1]:** `numeric(7,4)` · **Score [0,100]:** `numeric(5,2)` · **Currency:** `char(3)` ISO-4217 (default `SAR`). All tables carry `created_at`; mutable tables carry `updated_at` (trigger-maintained); user-editable tables carry `deleted_at` (soft delete).

### 2.1 `users` — profile (1:1 with `auth.users`)
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK, FK→`auth.users` cascade | Same id as Auth user |
| email | citext | unique | Case-insensitive mirror of Auth email |
| full_name / display_name | text | | |
| preferred_language | `app_language` | not null, default `ar` | `ar`/`en` for RTL UI |
| preferred_calendar | `calendar_pref` | not null, default `hijri` | `hijri`/`gregorian` |
| base_currency | char(3) | not null, default `SAR`, regex `^[A-Z]{3}$` | |
| country_code | char(2) | not null, default `SA` | |
| timezone | text | not null, default `Asia/Riyadh` | |
| onboarding_completed | boolean | not null, default false | |
| disclaimer_accepted_at | timestamptz | | "advice-free" acknowledgement timestamp |
| created_at / updated_at / deleted_at | timestamptz | | |

### 2.2 `securities` — instrument master (reference data)
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| symbol | text | not null, unique w/ market | Tadawul ticker e.g. `2222` |
| isin | char(12) | unique | |
| name_en / name_ar | text | not null | Bilingual |
| market | `market_code` | not null, default `tadawul` | `tadawul`/`nomu`/`other` |
| asset_class | `asset_class` | not null, default `equity` | equity/etf/reit/sukuk/fund/cash/other |
| sector_en / sector_ar | text | | Drives diversification sub-score |
| currency | char(3) | not null, default `SAR` | |
| lot_size | integer | not null, default 1, ≥1 | |
| is_active | boolean | not null, default true | |
| metadata | jsonb | not null, default `{}` | |
| **Indexes** | | `symbol`, partial `is_active`, `sector_en` | |

### 2.3 `portfolios`
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| user_id | uuid | not null, FK→`users` cascade | |
| name | text | not null, len 1–120, unique (active) per user | |
| base_currency | char(3) | not null, default `SAR` | |
| is_primary | boolean | not null, default false; **one primary per user** | partial unique index |
| target_allocation | jsonb | not null, default `{}` | Target weights → `BalanceVsTarget` sub-score |
| **Indexes** | | `user_id`; partial unique on primary & name | |

### 2.4 `holdings` — current aggregate position (materialized)
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| portfolio_id | uuid | not null, FK cascade | |
| security_id | uuid | not null, FK restrict | |
| quantity | numeric(20,6) | not null, default 0, ≥0 | |
| average_cost | numeric(18,4) | not null, default 0, ≥0 | Avg cost / متوسط التكلفة |
| cost_basis | numeric(24,4) | **generated** `quantity*average_cost` stored | |
| realized_pnl | numeric(20,4) | not null, default 0 | |
| last_transaction_at | timestamptz | | |
| **Unique** | | `(portfolio_id, security_id)` | one row per position |

### 2.5 `transactions` — ledger
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| portfolio_id | uuid | not null, FK cascade | |
| security_id | uuid | FK restrict, **nullable** | required for security legs |
| type | `transaction_type` | not null | buy/sell/deposit/withdrawal/fee/dividend_cash/adjustment |
| trade_date | date | not null | |
| settlement_date | date | ≥ trade_date | |
| quantity | numeric(20,6) | ≥0; **required for buy/sell/adjustment**, null for cash | CHECK enforces leg shape |
| price | numeric(18,4) | ≥0 | |
| gross_amount / net_amount | numeric(20,4) | net not null | |
| fees | numeric(18,4) | not null, default 0, ≥0 | Informational brokerage context |
| fx_rate | numeric(18,8) | not null, default 1, >0 | |
| external_ref | text | unique per portfolio (when present) | **idempotent broker import** |
| **Indexes** | | `(portfolio_id, trade_date desc)`, `security_id`, `type` | |

### 2.6 `dividends`
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| portfolio_id / security_id | uuid | not null, FK | |
| transaction_id | uuid | FK→`transactions` set null | links cash leg |
| ex_date / record_date / pay_date | date | pay_date not null; record ≥ ex | |
| amount_per_share | numeric(18,6) | ≥0 | |
| gross_amount / net_amount | numeric(20,4) | not null, ≥0 | |
| withholding_tax | numeric(18,4) | not null, default 0, ≥0 | |
| purification_flagged | boolean | not null, default false | **informational** Shariah note only |
| purification_amount | numeric(18,4) | ≥0 | |

### 2.7 `goals`
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| user_id | uuid | not null, FK cascade | |
| portfolio_id | uuid | FK set null, **optional** scope | |
| target_amount | numeric(20,4) | not null, >0 | |
| current_amount | numeric(20,4) | not null, default 0, ≥0 | |
| target_date | date | | |
| status | `goal_status` | not null, default `active` | active/achieved/paused/cancelled |
| priority | smallint | not null, default 0 | |

### 2.8 `opportunity_scores` — Opportunity Engine output
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| portfolio_id / security_id | uuid | not null, FK | candidate security |
| session_id | uuid | not null | groups one engine run |
| amount | numeric(20,4) | not null, >0 | amount being modelled |
| current_/projected_weight | numeric(7,4) | [0,1] | التوزيع before/after |
| current_/projected_avg_cost | numeric(18,4) | | متوسط التكلفة before/after |
| current_/projected_concentration | numeric(7,4) | [0,1] | مخاطر التركّز before/after |
| mizan_score_before / _after | numeric(5,2) | [0,100] | before→after delta |
| opportunity_impact | numeric(5,2) | not null, [0,100] | normalized composite (§15.3 PRD) |
| rank | smallint | ≥1 | |
| rationale_en / rationale_ar | text | | bilingual one-line "why?" |
| inputs | jsonb | not null, default `{}` | price used / assumptions snapshot |
| **Unique** | | `(session_id, security_id)` | |

### 2.9 `mizan_scores` — score history
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | uuid | PK | |
| portfolio_id | uuid | not null, FK cascade | |
| score | numeric(5,2) | not null, [0,100] | المؤشر |
| band | `mizan_band` | not null | concentrated/moderate/balanced |
| diversification / concentration_control / balance_vs_target / cost_health | numeric(5,2) | [0,100] | the four sub-scores |
| weights | jsonb | not null, default `{0.35,0.30,0.20,0.15}` | formula weights persisted for audit |
| methodology_version | text | not null, default `v1` | |
| holdings_snapshot | jsonb | | positions used |
| **Index** | | `(portfolio_id, computed_at desc)` | |

### 2.10 `market_prices` — daily OHLCV (range-partitioned by year)
| Column | Type | Constraints | Notes |
|---|---|---|---|
| security_id | uuid | FK restrict; PK part | |
| price_date | date | PK part; **partition key** | |
| open/high/low/close | numeric(18,4) | close not null, all ≥0 | |
| previous_close / adj_close | numeric(18,4) | ≥0 | |
| volume | bigint | ≥0 | |
| source | text | | data vendor |
| **PK** | | `(security_id, price_date)` | partitions: 2025/2026/2027 + default |

### 2.11 `audit_logs` — append-only (range-partitioned by year)
| Column | Type | Constraints | Notes |
|---|---|---|---|
| id | bigint | identity; PK part | |
| occurred_at | timestamptz | not null, default now(); PK part; **partition key** | |
| actor_id | uuid | | `auth.uid()` (null = system) |
| actor_role | text | | from JWT claim |
| action | `audit_action` | not null | insert/update/delete |
| table_name / record_id | text | not null | |
| old_data / new_data | jsonb | | full row snapshots |
| ip_address | inet | | from `x-forwarded-for` |
| user_agent / request_id | text / uuid | | request context |
| **PK** | | `(id, occurred_at)` | partitions: 2026/2027 + default |

---

## 3. Migration Strategy

**Tooling.** Supabase CLI migrations — ordered, immutable, version-controlled SQL.

```
supabase/
├─ migrations/
│  ├─ 20260604000100_extensions_and_enums.sql   -- extensions + enum types
│  ├─ 20260604000200_functions.sql              -- set_updated_at, is_portfolio_owner, fn_audit
│  ├─ 20260604000300_tables.sql                 -- tables, FKs, constraints, indexes, partitions
│  ├─ 20260604000400_triggers.sql               -- updated_at + audit triggers
│  ├─ 20260604000500_views.sql                  -- latest_prices, valuations, summary
│  ├─ 20260604000600_rls.sql                     -- enable + force RLS, policies
│  └─ 20260604000700_auth_hook.sql              -- auto-provision public.users
└─ seed.sql                                      -- sample Tadawul securities
```

**Workflow**
1. **Local:** `supabase start` → `supabase db reset` (applies all migrations + seed).
2. **New change:** `supabase migration new <name>` → edit → `supabase db reset` to verify clean apply.
3. **CI:** spin a fresh Postgres, run `supabase db reset`, run schema/RLS tests (pgTAP), block merge on failure.
4. **Deploy:** `supabase db push` to staging → smoke test → production. Promote the *same* migration files; never hand-edit prod.

**Principles**
- **Forward-only & immutable** — never edit a merged migration; always add a new one.
- **Expand → migrate → contract** for breaking changes: add new column/table (nullable/defaulted) → backfill in batches → switch app reads → drop old in a later release. Avoids long locks.
- **Backfill out-of-band** — large `UPDATE`s run in batched jobs, not inside the DDL migration.
- **Concurrent indexes in prod** — create heavy indexes with `CREATE INDEX CONCURRENTLY` (run outside a transaction; Supabase migrations support this via a dedicated migration with no surrounding `BEGIN`).
- **Partition maintenance** — a scheduled job (pg_cron) pre-creates next year's `market_prices_*` / `audit_logs_*` partitions and detaches/archives aged ones to cold storage. The `*_default` partitions guarantee inserts never fail meanwhile.
- **Rollback** — prefer roll-*forward* (a new corrective migration). Keep DB backups / PITR (Supabase) for true disaster recovery.
- **Holdings consistency** — `holdings` is a projection of `transactions`; maintain it via a trigger or a transactional service function, and provide a `recompute_holdings(portfolio_id)` routine to rebuild from the ledger.

---

## 4. Security Considerations

### 4.1 Row Level Security (primary control)
- RLS is **enabled and `FORCE`d** on every table — deny-by-default; no row is visible without a matching policy.
- User-owned tables: access gated by `auth.uid()` directly (`users`, `portfolios`, `goals`) or via the `is_portfolio_owner()` `SECURITY DEFINER` helper (`holdings`, `transactions`, `dividends`, `opportunity_scores`, `mizan_scores`).
- Reference data (`securities`, `market_prices`): `SELECT` for `authenticated`, **no write policy** → only `service_role` (backend ingest) can write.
- `audit_logs`: no user policy at all → unreachable from client keys; written only by the `SECURITY DEFINER` trigger; readable only via `service_role`/admin.

### 4.2 Key & role hygiene
- **`anon` / `authenticated`** keys are public-by-design and constrained entirely by RLS — assume the client can attempt any query.
- **`service_role`** bypasses RLS: keep it server-side only (Edge Functions, backend jobs). Never ship it to mobile/web clients.
- All `SECURITY DEFINER` functions pin `search_path = public` to prevent search-path hijacking.

### 4.3 Data integrity as a security control
- Enum types + `CHECK` constraints (currency regex, `[0,1]` ratios, `[0,100]` scores, transaction-leg shape) reject malformed/abusive input at the DB boundary.
- `FK ... ON DELETE RESTRICT` on `securities` prevents reference-data deletion while positions exist; `CASCADE` from `users`/`portfolios` guarantees clean teardown on account deletion (GDPR/PDPL "right to erasure").
- Idempotent imports via `external_ref` unique index prevent duplicate-trade injection.

### 4.4 Auditability & compliance
- Append-only `audit_logs` capture actor, action, before/after row images, IP, user-agent, request id — supporting incident forensics and financial-data accountability.
- `mizan_scores.weights` + `methodology_version` and `opportunity_scores.inputs` persist *how* every number was produced — essential for an **advice-free** product that must always be able to explain ("why?") a score and prove no recommendation was issued.

### 4.5 Privacy / residency (Saudi PDPL)
- Minimize PII in `public.users`; authentication secrets stay in Supabase-managed `auth` schema.
- Soft delete (`deleted_at`) for UX undo; hard-delete + `auth.users` removal cascades all owned data for erasure requests.
- Choose a Supabase region appropriate for data-residency expectations; enable **PITR** and automated backups; encrypt at rest (managed) and enforce TLS in transit.
- Consider column-level encryption (pgsodium/Vault) only if regulatory needs exceed at-rest encryption — avoid by default to keep analytics queryable.

### 4.6 Operational guardrails
- Statement timeouts and connection pooling (Supavisor) to blunt resource-exhaustion.
- Rate-limit the Opportunity Engine write path at the API layer (PRD target: recalculation < 500 ms for ≤30 holdings) and cap `opportunity_scores` rows per session.
- The audit trigger swallows its own errors so logging can never break a user's financial transaction.
```
