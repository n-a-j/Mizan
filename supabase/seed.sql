-- =============================================================================
-- Mizan · Seed — sample Tadawul securities (reference data only)
-- Loaded by `supabase db reset`. Safe to re-run (idempotent on symbol,market).
-- =============================================================================

insert into public.securities (symbol, isin, name_en, name_ar, market, asset_class, sector_en, sector_ar, currency)
values
  ('2222', 'SA14TG012N13', 'Saudi Aramco',           'أرامكو السعودية',      'tadawul', 'equity', 'Energy',        'الطاقة',         'SAR'),
  ('1120', 'SA0007879048', 'Al Rajhi Bank',          'مصرف الراجحي',         'tadawul', 'equity', 'Banks',         'البنوك',          'SAR'),
  ('2010', 'SA0007879600', 'SABIC',                  'سابك',                 'tadawul', 'equity', 'Materials',     'المواد الأساسية', 'SAR'),
  ('7010', 'SA0007879485', 'STC',                    'الاتصالات السعودية',   'tadawul', 'equity', 'Telecom',       'الاتصالات',       'SAR'),
  ('1180', 'SA0007879675', 'Saudi National Bank',    'البنك الأهلي السعودي', 'tadawul', 'equity', 'Banks',         'البنوك',          'SAR'),
  ('2350', 'SA0007879733', 'Saudi Kayan',            'كيان السعودية',        'tadawul', 'equity', 'Materials',     'المواد الأساسية', 'SAR'),
  ('4002', 'SA122M7L1Q19', 'Mouwasat Medical',       'المواساة',             'tadawul', 'equity', 'Health Care',   'الرعاية الصحية',  'SAR')
on conflict (symbol, market) do nothing;
