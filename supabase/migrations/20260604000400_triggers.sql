-- =============================================================================
-- Mizan · 0004 · Triggers (updated_at + audit)
-- =============================================================================

-- ---- updated_at triggers ---------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'securities','users','portfolios','holdings','transactions',
    'dividends','goals'
  ]
  loop
    execute format(
      'drop trigger if exists trg_set_updated_at on public.%I;', t);
    execute format(
      'create trigger trg_set_updated_at before update on public.%I
         for each row execute function public.set_updated_at();', t);
  end loop;
end $$;

-- ---- Audit triggers --------------------------------------------------------
-- Attach to user-owned, mutable tables carrying financial meaning.
-- (market_prices/mizan_scores/opportunity_scores are high-volume, system-
--  generated, and intentionally excluded; add selectively if needed.)
do $$
declare t text;
begin
  foreach t in array array[
    'users','portfolios','holdings','transactions','dividends','goals'
  ]
  loop
    execute format(
      'drop trigger if exists trg_audit on public.%I;', t);
    execute format(
      'create trigger trg_audit after insert or update or delete on public.%I
         for each row execute function public.fn_audit();', t);
  end loop;
end $$;
