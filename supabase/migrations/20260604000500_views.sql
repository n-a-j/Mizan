-- =============================================================================
-- Mizan · 0005 · Helper Views
-- =============================================================================
-- security_invoker = on  →  views respect the querying user's RLS, so the
-- underlying base-table policies still apply (PostgreSQL 15+ / Supabase).
-- =============================================================================

-- ---- Latest price per security (drives current valuation) ------------------
create or replace view public.latest_prices
with (security_invoker = on) as
select distinct on (mp.security_id)
       mp.security_id,
       mp.price_date,
       mp.close,
       mp.previous_close,
       mp.currency
from public.market_prices mp
order by mp.security_id, mp.price_date desc;

-- ---- Holdings enriched with live market value & unrealized P&L --------------
create or replace view public.holding_valuations
with (security_invoker = on) as
select
  h.id                                              as holding_id,
  h.portfolio_id,
  h.security_id,
  s.symbol,
  s.name_en,
  s.name_ar,
  s.sector_en,
  h.quantity,
  h.average_cost,
  h.cost_basis,
  lp.close                                          as last_price,
  (h.quantity * lp.close)                           as market_value,
  (h.quantity * lp.close) - h.cost_basis            as unrealized_pnl,
  h.currency,
  lp.price_date                                     as priced_on
from public.holdings h
join public.securities s   on s.id = h.security_id
left join public.latest_prices lp on lp.security_id = h.security_id;

-- ---- Portfolio totals + latest Mizan Score ---------------------------------
create or replace view public.portfolio_summary
with (security_invoker = on) as
select
  p.id                                              as portfolio_id,
  p.user_id,
  p.name,
  p.base_currency,
  coalesce(sum(hv.market_value), 0)                 as total_market_value,
  coalesce(sum(hv.cost_basis), 0)                   as total_cost_basis,
  coalesce(sum(hv.unrealized_pnl), 0)               as total_unrealized_pnl,
  count(hv.holding_id)                              as positions,
  ms.score                                          as latest_mizan_score,
  ms.band                                           as latest_mizan_band,
  ms.computed_at                                    as mizan_computed_at
from public.portfolios p
left join public.holding_valuations hv on hv.portfolio_id = p.id
left join lateral (
  select score, band, computed_at
  from public.mizan_scores m
  where m.portfolio_id = p.id
  order by m.computed_at desc
  limit 1
) ms on true
where p.deleted_at is null
group by p.id, p.user_id, p.name, p.base_currency, ms.score, ms.band, ms.computed_at;
