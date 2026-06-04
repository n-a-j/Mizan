# Mizan — System Architecture

**Author:** Principal Architecture
**Stack:** Expo (React Native) · TypeScript · Supabase (Auth · Postgres · Edge Functions · Realtime · Storage) · PostgreSQL · Yahoo Finance provider layer
**Product constraints (from PRD):** advice-free · SAR/Tadawul-first · Hijri/Gregorian · RTL Arabic · **offline read of last-synced portfolio** · Opportunity Engine recompute **< 500 ms** for ≤30 holdings · cold start **< 3 s**.

---

## 0. Guiding principles

1. **Thin server, smart client for *analysis*.** The Opportunity Engine and Mizan Score are pure, deterministic functions of the user's own inputs. They run **client-side** (a shared TS domain package) to meet the <500 ms / offline / "advice-free & explainable" requirements. The server *persists* results for history, never to gate the UX.
2. **The client never touches Yahoo directly.** All market data flows through a server-side **Provider Abstraction** in Edge Functions → normalized → `market_prices`. This protects against CORS, rate limits, ToS, and vendor lock-in, and lets us swap Yahoo → Tadawul official feed later behind one interface.
3. **RLS is the security backbone.** Every read/write is constrained by Postgres Row Level Security; the app ships only the public `anon`/`authenticated` keys. `service_role` lives only inside Edge Functions.
4. **Offline-first, server-authoritative.** Client caches are projections; the DB is the source of truth. Mutations queue offline and reconcile.
5. **Layered & swappable.** Presentation → Domain → Repository → Infrastructure. Dependencies point inward; domain has zero framework imports.

---

## 1. System context (C4 L1)

```mermaid
flowchart TB
    subgraph Device["📱 Mobile (Expo RN / TS)"]
        UI[Screens & Components]
        DOM["Domain: Opportunity Engine + Mizan Score (pure TS)"]
        REPO[Repositories]
        CACHE["Local cache: React Query + MMKV"]
        SEC[SecureStore: tokens]
    end

    subgraph Supabase["☁️ Supabase"]
        AUTH[Auth / JWT]
        PG[(PostgreSQL + RLS)]
        RT[Realtime]
        EF[Edge Functions - Deno/TS]
        ST[Storage]
    end

    YF[(Yahoo Finance API)]
    CRON[Supabase Cron / pg_cron]

    UI --> DOM --> REPO --> CACHE
    REPO -->|"supabase-js (anon JWT)"| AUTH
    REPO -->|"PostgREST + RPC"| PG
    REPO -->|"invoke()"| EF
    RT -->|price/holdings push| CACHE
    SEC --> AUTH
    CRON --> EF
    EF -->|"Provider layer (service_role)"| PG
    EF -->|fetch quotes/history| YF
    PG --> RT
```

---

## 2. Frontend Architecture

**Layered, feature-first.** Five layers, dependencies point inward:

```mermaid
flowchart LR
    P[Presentation<br/>screens · components · hooks] --> A[Application<br/>use-cases · query/mutation hooks · stores]
    A --> D[Domain<br/>models · Opportunity Engine · Mizan Score · validators]
    A --> R[Repositories<br/>interfaces + Supabase impl]
    R --> I[Infrastructure<br/>supabase client · MMKV · SecureStore · MarketData client · i18n]
    D -.no framework imports.-> D
```

- **Navigation:** Expo Router (file-based, typed routes, deep-linking for OAuth/PKCE callbacks).
- **Rendering:** function components + hooks; FlashList for long holdings/transaction lists; Reanimated/Skia for the Mizan gauge & before→after deltas.
- **i18n / RTL:** `i18next` + `react-i18next`; `I18nManager.forceRTL` for Arabic; Hijri via `dayjs` + `@umalqura/core`; SAR via `Intl.NumberFormat('ar-SA')`.
- **Domain package** (`src/domain` or `packages/core` in a monorepo): the Opportunity Engine and Mizan Score live here as pure, unit-tested functions — runnable on device (default) and re-usable in an Edge Function for server-side recompute/back-testing.
- **Accessibility:** dynamic type, screen-reader labels on every score with the bilingual "why?" explainer text colocated.

---

## 3. Backend Architecture

```mermaid
flowchart TB
    subgraph EF["Edge Functions (Deno / TS)"]
        Q[quotes - on-demand quote/search]
        SYNC[sync-prices - scheduled EOD + intraday]
        TX[record-transaction - optional server path]
        EXPORT[export-user-data - PDPL/GDPR]
        DEL[delete-account]
    end
    subgraph PG["PostgreSQL"]
        TBL[(Tables + RLS)]
        RPC["RPC: record_transaction, recompute_holdings, persist_mizan_score"]
        VIEW["Views: latest_prices, holding_valuations, portfolio_summary"]
        CRONJ[pg_cron jobs]
    end
    PROV["Market Data Provider Layer<br/>(YahooFinanceProvider + Normalizer)"]

    Q --> PROV --> TBL
    SYNC --> PROV
    CRONJ --> SYNC
    TX --> RPC --> TBL
    RPC --> VIEW
    EXPORT --> TBL
    DEL --> TBL
```

- **Supabase Postgres** — the schema from `DATABASE_DESIGN.md` with RLS forced. Mutations that must stay consistent (a trade must update `holdings` atomically) are wrapped in **`SECURITY DEFINER` RPC functions** so the client calls `rpc('record_transaction', …)` rather than issuing multiple unguarded writes.
- **Edge Functions (Deno/TS):** stateless, hold `service_role` + provider config (EAS/Supabase secrets). Responsibilities: provider proxy, scheduled price ingestion, privacy operations. They are the *only* component allowed to call Yahoo or use `service_role`.
- **Scheduling:** `pg_cron` (or Supabase Scheduled Functions) triggers `sync-prices` — EOD for `market_prices`, and a faster cadence during Tadawul hours (Sun–Thu, 10:00–15:00 Riyadh) gated by a market-calendar check.
- **Realtime:** publication on `market_prices` (and a user's `holdings`) → client subscribes for live valuation without polling.

---

## 4. Folder Structure

```
mizan/
├─ app/                              # Expo Router routes (file-based)
│  ├─ (auth)/                        # sign-in, otp, biometric-lock
│  ├─ (tabs)/                        # portfolio, opportunity, insights, settings
│  │  ├─ portfolio/[id].tsx
│  │  └─ opportunity/index.tsx
│  └─ _layout.tsx                    # providers: QueryClient, i18n, theme, auth gate
│
├─ src/
│  ├─ domain/                        # PURE — no React, no Supabase
│  │  ├─ models/                     # Portfolio, Holding, Security, MizanScore…
│  │  ├─ opportunity/                # opportunityEngine.ts (+ .test.ts)
│  │  ├─ mizan/                      # mizanScore.ts  (0.35/0.30/0.20/0.15)
│  │  └─ shared/                     # money.ts, ratios.ts, result.ts, errors.ts
│  │
│  ├─ data/
│  │  ├─ repositories/               # interfaces + supabase implementations
│  │  │  ├─ PortfolioRepository.ts
│  │  │  ├─ HoldingRepository.ts
│  │  │  ├─ TransactionRepository.ts
│  │  │  ├─ MarketDataRepository.ts
│  │  │  └─ index.ts                 # DI container / factory
│  │  ├─ mappers/                    # row ↔ domain model
│  │  └─ dto/                        # generated Supabase types re-exported
│  │
│  ├─ application/
│  │  ├─ queries/                    # useHoldings, usePortfolioSummary…
│  │  ├─ mutations/                  # useRecordTransaction (optimistic)
│  │  ├─ stores/                     # zustand: opportunitySession, ui, locale
│  │  └─ usecases/                   # runOpportunitySession, refreshPrices
│  │
│  ├─ infrastructure/
│  │  ├─ supabase/client.ts          # typed createClient + SecureStore adapter
│  │  ├─ storage/mmkv.ts             # KV + React Query persister
│  │  ├─ marketdata/client.ts        # calls EF `quotes` (never Yahoo direct)
│  │  ├─ i18n/                       # ar/en bundles, RTL bootstrap
│  │  └─ monitoring/sentry.ts
│  │
│  ├─ ui/                            # design system: tokens, primitives, charts
│  └─ config/                        # env, feature flags, market calendar
│
├─ packages/core/                    # (optional monorepo) shared domain for app + edge
│
├─ supabase/
│  ├─ migrations/                    # ordered SQL (see DATABASE_DESIGN.md)
│  ├─ functions/                     # edge functions (deno)
│  │  ├─ _shared/provider/           # MarketDataProvider, YahooFinanceProvider, normalizer
│  │  ├─ quotes/index.ts
│  │  ├─ sync-prices/index.ts
│  │  ├─ export-user-data/index.ts
│  │  └─ delete-account/index.ts
│  ├─ seed.sql
│  └─ config.toml
│
├─ __tests__/                        # domain unit tests, repo integration tests
├─ app.config.ts · eas.json · tsconfig.json · package.json
```

---

## 5. State Management

Three stores with **strict, non-overlapping responsibilities**:

| Concern | Tool | Notes |
|---|---|---|
| **Server state** (portfolios, holdings, prices, scores) | **TanStack Query** | single source for remote data; never copied into Zustand. SWR, optimistic mutations, retry. |
| **Ephemeral UI / session state** (opportunity inputs, filters, modal state, active locale) | **Zustand** | tiny, selector-based; the in-progress Opportunity *session* (amount, candidates) lives here until persisted. |
| **Persisted KV** (settings, last locale, biometric pref, **query-cache snapshot**) | **MMKV** | synchronous, fast; backs `persistQueryClient` for offline read. |
| **Secrets** (JWT access/refresh) | **expo-secure-store** | encrypted keystore/keychain; wired as the supabase-js storage adapter. |

```mermaid
flowchart LR
    SB[(Supabase)] <-->|fetch/mutate| RQ[TanStack Query cache]
    RQ <-->|persist/restore| MMKV[(MMKV)]
    RQ --> UI[Components]
    ZU[Zustand UI/session] --> UI
    UI -->|run engine| ENG[Domain engine - pure]
    ENG -->|persist result| RQ
```

**Offline read** = `persistQueryClient` rehydrates the last `holdings`/`portfolio_summary`/`latest_prices` from MMKV on cold start → user sees their last-synced portfolio in <3 s with zero network.

---

## 6. API Layer

- **Generated types:** `supabase gen types typescript` → `database.types.ts`, re-exported as DTOs. The client is fully type-safe end-to-end.
- **Single typed client** (`infrastructure/supabase/client.ts`) with the SecureStore adapter + autorefresh. No component imports `supabase-js` directly — only repositories do.
- **Three call shapes**, all funneled through repositories:
  1. **PostgREST** (`.from('holdings').select()`) for simple reads — RLS-guarded.
  2. **RPC** (`.rpc('record_transaction', …)`) for transactional/atomic writes.
  3. **Edge invoke** (`functions.invoke('quotes', …)`) for provider-backed/privileged ops.
- **Edge contract:** every function returns `{ data, error: { code, message, requestId } }` with proper HTTP status; the API layer normalizes this into the domain `Result` type.

```ts
// infrastructure/supabase/client.ts
export const supabase = createClient<Database>(URL, ANON_KEY, {
  auth: { storage: SecureStoreAdapter, autoRefreshToken: true, persistSession: true, detectSessionInUrl: false },
  global: { headers: { 'x-app-version': appVersion } },
});
```

---

## 7. Repository Pattern

One interface per aggregate; Supabase implementation; mappers convert rows ↔ domain models; everything returns a `Result<T, AppError>` (no throwing across the boundary).

```ts
// domain/shared/result.ts
export type Result<T, E = AppError> = { ok: true; value: T } | { ok: false; error: E };

// data/repositories/TransactionRepository.ts
export interface TransactionRepository {
  list(portfolioId: string, opts?: Page): Promise<Result<Transaction[]>>;
  record(input: NewTransaction): Promise<Result<Transaction>>;   // → rpc('record_transaction')
}

export class SupabaseTransactionRepository implements TransactionRepository {
  constructor(private db: SupabaseClient<Database>) {}

  async record(input: NewTransaction): Promise<Result<Transaction>> {
    const { data, error } = await this.db.rpc('record_transaction', toRpcArgs(input));
    if (error) return fail(mapPostgrestError(error));      // atomic: ledger + holdings updated server-side
    return ok(toDomainTransaction(data));
  }
}
```

**Why:** isolates the rest of the app from Supabase, makes the domain trivially unit-testable with in-memory fakes, and lets us migrate to a different backend by swapping one implementation. A small **DI factory** (`repositories/index.ts`) wires the live client (or fakes in tests).

---

## 8. Market Data Abstraction Layer

The crux of vendor independence. Lives **server-side** in `supabase/functions/_shared/provider`.

```mermaid
flowchart TB
    APP[App] -->|invoke quotes / read market_prices| EF
    subgraph EF["Edge Function"]
        IFACE["MarketDataProvider (interface)"]
        YF[YahooFinanceProvider]
        NORM[Normalizer: Yahoo → Security/Price]
        RL[RateLimiter + Retry/Backoff + CircuitBreaker]
        IFACE --> YF --> NORM
        YF --> RL
    end
    EF -->|upsert| MP[(market_prices / securities)]
    NORM -.future.-> TAD[TadawulProvider]
    NORM -.future.-> RFT[RefinitivProvider]
```

```ts
// _shared/provider/MarketDataProvider.ts
export interface MarketDataProvider {
  readonly name: string;
  getQuote(symbol: string): Promise<Quote>;
  getHistorical(symbol: string, range: DateRange): Promise<Candle[]>;
  search(query: string): Promise<SecurityRef[]>;
}
```

- **Symbol mapping:** internal Tadawul `2222` ↔ Yahoo `2222.SR`. The normalizer owns this so the rest of the system never sees vendor formats.
- **Resilience:** token-bucket rate limiter, exponential backoff with jitter, and a circuit breaker that trips to **serve last-good `market_prices`** rather than fail the UI (prices are inherently stale-tolerant).
- **Provider registry + fallback chain:** `[YahooFinanceProvider, …future]`; first healthy provider wins. Swapping vendors is a config change, not a refactor.
- **Strict boundary:** the mobile client has **no** Yahoo knowledge; it reads `market_prices`/`latest_prices` (cached reference data via RLS) or calls the `quotes` function for on-demand lookups.

---

## 9. Caching Strategy

Four tiers, each with deliberate TTL and invalidation:

```mermaid
flowchart LR
    L1["L1 React Query (RAM)"] --> L2["L2 MMKV (device, persisted)"]
    L2 --> L3["L3 market_prices (Postgres = vendor cache)"]
    L3 --> L4["L4 Edge in-memory / Deno KV (short)"]
    L4 --> YF[(Yahoo)]
```

| Tier | Holds | TTL / policy | Invalidation |
|---|---|---|---|
| **L1** React Query | all server reads | `staleTime`: prices 60 s (market hours) / EOD off-hours; reference data 24 h | mutation → `invalidateQueries` |
| **L2** MMKV | snapshot of L1 | persisted; rehydrated on cold start (**offline read**) | version-busted on schema/app upgrade |
| **L3** `market_prices` | normalized vendor data | EOD authoritative; intraday refreshed by `sync-prices` | upsert on `(security_id, price_date)` |
| **L4** Edge KV | hot quotes | 30–60 s | TTL only |

**Pattern:** stale-while-revalidate everywhere user-facing. The Opportunity Engine always runs on whatever prices L1/L2 hold so it stays instant and offline-capable; a banner shows `priced_on` when data is stale.

---

## 10. Error Handling Strategy

```mermaid
flowchart TB
    SRC[Supabase / Edge / Provider / Validation] --> MAP[Error mappers → AppError taxonomy]
    MAP --> RES["Result<T, AppError> (repositories)"]
    RES --> Q[React Query onError + retry policy]
    Q --> GLOB[Global QueryCache error handler → toast/log]
    Q --> EB[React Error Boundaries - screen fallback]
    MAP --> SENTRY[Sentry: breadcrumbs + requestId]
```

- **Taxonomy** (`domain/shared/errors.ts`): `NetworkError`, `AuthError`, `ValidationError` (zod), `NotFoundError`, `ConflictError`, `RateLimitError`, `ProviderError`, `UnknownError` — each with a stable `code`, a bilingual user message key, and `retryable: boolean`.
- **Repositories return `Result`** (no thrown errors crossing layers); hooks surface typed errors to the UI.
- **Retry:** React Query retries only `retryable` errors with backoff; non-retryable (validation/auth) fail fast.
- **Offline mutation queue:** failed writes (e.g., `record_transaction`) are queued in MMKV and replayed on reconnect, with conflict resolution via the server RPC (idempotent on `external_ref`).
- **Edge errors** carry a `requestId` correlatable with Sentry + `audit_logs` for forensics.

---

## 11. Authentication Strategy

```mermaid
sequenceDiagram
    participant U as User
    participant App
    participant SS as SecureStore
    participant Auth as Supabase Auth
    participant PG as Postgres (RLS)

    U->>App: Phone/email OTP or Apple/Google (PKCE)
    App->>Auth: signInWithOtp / OAuth (deep link)
    Auth-->>App: access JWT + refresh token
    App->>SS: store tokens (encrypted)
    App->>U: Biometric lock (expo-local-authentication)
    App->>PG: requests carry JWT → auth.uid()
    PG-->>App: only this user's rows (RLS)
    Note over App,Auth: autoRefreshToken rotates JWT silently
```

- **Methods:** phone OTP (primary for KSA), email magic link/OTP, Apple & Google (PKCE deep-link flow). New `auth.users` → trigger auto-provisions `public.users`.
- **Token storage:** `expo-secure-store` (Keychain/Keystore) as the supabase-js storage adapter; never AsyncStorage.
- **App lock:** optional biometric gate on resume/cold start.
- **Authorization = RLS.** The JWT's `auth.uid()` drives every policy; there is no separate authz layer to drift out of sync.

---

## 12. Security Controls

| Layer | Control |
|---|---|
| **Data** | RLS forced on all tables; `SECURITY DEFINER` RPCs with pinned `search_path`; append-only `audit_logs`. |
| **Keys/secrets** | Only `anon` key in the app; `service_role` + Yahoo config in Edge secrets (EAS/Supabase). No secret in the bundle or OTA. |
| **Transport** | TLS everywhere; optional certificate pinning for the Supabase host. |
| **Client** | `expo-secure-store` for tokens; input validation with **zod** at every boundary; jailbreak/root signal → restrict sensitive actions; disable screenshots on lock screen (optional). |
| **Provider** | Yahoo reachable only server-side; rate-limit + circuit-breaker prevent abuse/ban. |
| **Supply chain** | EAS build provenance; signed OTA updates; dependency pinning + audit in CI. |
| **Privacy (PDPL)** | Region selection for residency; data-minimization in `public.users`; self-service export + cascade delete; advice-free guarantees enforced by storing methodology/inputs for every score. |
| **Observability** | Sentry (PII-scrubbed) + Supabase logs + `audit_logs` give a correlatable trail via `requestId`. |

---

## 13. Backup Strategy

| Mechanism | Scope | RPO / cadence | RTO |
|---|---|---|---|
| **Supabase automated backups** | full DB | daily | hours |
| **Point-in-Time Recovery (PITR)** | full DB WAL | ≈ minutes | minutes–hours |
| **Logical export** (`pg_dump`) to object storage | full DB | scheduled (e.g., nightly) off-region | hours |
| **Partition archival** | aged `market_prices_*` / `audit_logs_*` | monthly job detaches → cold storage | n/a (reference) |
| **Schema as code** | migrations in git | every commit | instant rebuild |
| **User data export** | one user's data | on demand (PDPL) | seconds |

- **Restore drills** on a quarterly cadence into a scratch project to validate RPO/RTO — a backup is only real once a restore has been proven.
- **Tiered RPO:** transactional tables (ledger, holdings) are PITR-critical; `market_prices` is reproducible from the provider, so it tolerates a looser RPO.
- **Disaster runbook** documents: trigger criteria, PITR target selection, app maintenance mode (feature flag), and post-restore reconciliation (`recompute_holdings` from the ledger).

---

## 14. End-to-end flows

**Record a trade (atomic + optimistic):**
```mermaid
sequenceDiagram
    participant UI
    participant RQ as React Query
    participant Repo
    participant RPC as record_transaction()
    UI->>RQ: mutate(newTx) — optimistic update of holdings cache
    RQ->>Repo: record(newTx)
    Repo->>RPC: rpc(record_transaction)  (idempotent on external_ref)
    RPC-->>Repo: tx + updated holding (single txn)
    Repo-->>RQ: Result.ok
    RQ->>UI: invalidate holdings/portfolio_summary; recompute Mizan Score (client) → persist
    Note over RQ,UI: on failure → rollback optimistic + queue offline
```

**Price sync (server, scheduled):**
```mermaid
sequenceDiagram
    participant Cron
    participant SYNC as sync-prices EF
    participant Prov as YahooFinanceProvider
    participant PG as market_prices
    participant RT as Realtime
    Cron->>SYNC: trigger (market-hours aware)
    SYNC->>Prov: getQuote/getHistorical (rate-limited)
    Prov-->>SYNC: normalized candles
    SYNC->>PG: upsert (security_id, price_date)
    PG->>RT: change event
    RT-->>Clients: push → React Query updates valuation
```
