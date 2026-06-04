-- =============================================================================
-- Mizan · 0001 · Extensions & Enumerated Types
-- =============================================================================
-- Target: Supabase (PostgreSQL 15+)
-- Idempotent where practical. Run inside Supabase migration pipeline.
-- =============================================================================

-- ---- Extensions ------------------------------------------------------------
create extension if not exists "pgcrypto";   -- gen_random_uuid()
create extension if not exists "citext";      -- case-insensitive email
create extension if not exists "btree_gist";  -- exclusion / range helpers (future)

-- ---- Enumerated types ------------------------------------------------------
-- Controlled vocabularies. Prefer enums over free text for closed domains.

do $$ begin
  create type public.app_language as enum ('ar', 'en');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.calendar_pref as enum ('hijri', 'gregorian');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.market_code as enum ('tadawul', 'nomu', 'other');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.asset_class as enum ('equity', 'etf', 'reit', 'sukuk', 'fund', 'cash', 'other');
exception when duplicate_object then null; end $$;

-- Transaction taxonomy. Cash legs (deposit/withdrawal/fee/dividend_cash) carry
-- no security_id; security legs (buy/sell/adjustment) require one.
do $$ begin
  create type public.transaction_type as enum (
    'buy', 'sell', 'deposit', 'withdrawal', 'fee', 'dividend_cash', 'adjustment'
  );
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.goal_status as enum ('active', 'achieved', 'paused', 'cancelled');
exception when duplicate_object then null; end $$;

-- Descriptive Mizan Score band (never a recommendation; describes user's own portfolio).
do $$ begin
  create type public.mizan_band as enum ('concentrated', 'moderate', 'balanced');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.audit_action as enum ('insert', 'update', 'delete');
exception when duplicate_object then null; end $$;
