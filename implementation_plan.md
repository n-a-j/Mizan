# Implementation Plan — Mizan (ميزان) Premium Wealth-Management Prototype

A complete, exhaustive implementation plan for a production-ready interactive design-system explorer and high-fidelity mobile prototype — built as a single HTML file at `Mizan/index.html`.

---

## Deliverable Overview

| Item | Description |
|---|---|
| File | `Mizan/index.html` (self-contained, no build step) |
| Language | HTML5 + Vanilla CSS + Vanilla JS |
| Fonts | Google Fonts: Cairo, Tajawal (Arabic); Outfit (numerics/Latin) |
| Default Language | Arabic (RTL) |
| Theme | Dark Mode default, Light Mode toggle |
| Device Frame | High-fidelity iPhone 15 Pro emulator |
| Screens | 12 fully implemented |
| Design Explorer | Left sidebar with full system docs + live controls |

---

## 1. Design System

### 1.1 Typography

| Token | Family | Size | Weight | Usage |
|---|---|---|---|---|
| `--font-arabic` | Cairo, Tajawal | — | — | All Arabic content |
| `--font-latin` | Outfit | — | — | Numbers, EN labels |
| `--text-display` | — | 32px | 800 | Splash logo |
| `--text-heading` | — | 22px | 700 | Screen titles |
| `--text-subheading` | — | 17px | 600 | Section headers |
| `--text-body` | — | 14px | 400 | Default content |
| `--text-caption` | — | 11px | 400 | Supporting labels, timestamps |
| `--text-numeral` | Outfit | 28px | 800 | SAR amounts, Score values |

Line height: `1.6` for Arabic body, `1.4` for numbers.

### 1.2 Spacing Rules (4px Base Grid)

| Token | Value | Usage |
|---|---|---|
| `--space-xs` | 4px | Icon gaps, micro-padding |
| `--space-sm` | 8px | Chip internal padding |
| `--space-md` | 12px | List row padding |
| `--space-lg` | 16px | Card padding |
| `--space-xl` | 24px | Section gap |
| `--space-xxl` | 32px | Screen margin |

### 1.3 Border Radius

| Token | Value | Usage |
|---|---|---|
| `--radius-sm` | 8px | Inputs, chips, tags |
| `--radius-md` | 14px | Cards, list items |
| `--radius-lg` | 22px | Bottom sheets, Opportunity cards |
| `--radius-device` | 44px | iPhone device frame |
| `--radius-circle` | 50% | FAB, Avatar, Score gauge |

### 1.4 Color System — Both Modes

#### Dark Mode (default)
| Token | Value | Name |
|---|---|---|
| `--bg-app` | `#060f10` | Abyssal forest |
| `--surface-1` | `#0d2224` | Deep card |
| `--surface-2` | `#122b2e` | Elevated card |
| `--surface-3` | `#183438` | Hover surface |
| `--border` | `#1b3e42` | Divider |
| `--text-primary` | `#f2ede4` | Warm linen |
| `--text-secondary` | `#7da09c` | Muted sage |
| `--text-disabled` | `#3d6063` | Disabled |
| `--gold` | `#d4a832` | Sand gold primary |
| `--gold-soft` | `rgba(212,168,50,.15)` | Gold tint surface |
| `--teal` | `#10a39a` | Vibrant mint |
| `--teal-deep` | `#0b7872` | Pressed teal |
| `--teal-soft` | `rgba(16,163,154,.15)` | Teal tint |
| `--positive` | `#2ec98a` | Gain / Improved |
| `--negative` | `#e86046` | Loss / Worsened |
| `--warning` | `#d97c25` | Alert / Concentration |
| `--warning-soft` | `rgba(217,124,37,.12)` | Alert card bg |
| `--neutral` | `#5a7a78` | Neutral baseline |

#### Light Mode
| Token | Value | Name |
|---|---|---|
| `--bg-app` | `#f3f0e8` | Linen paper |
| `--surface-1` | `#ffffff` | Pure card |
| `--surface-2` | `#faf8f4` | Elevated card |
| `--surface-3` | `#f0ede5` | Hover |
| `--border` | `#e0dbd1` | Divider |
| `--text-primary` | `#0e2426` | Forest |
| `--text-secondary` | `#527370` | Muted teal |
| `--gold` | `#a87e1a` | Deep gold |
| `--teal` | `#0d7d77` | Deep teal |
| `--positive` | `#1a7a52` | Gain |
| `--negative` | `#b8412a` | Loss |
| `--warning` | `#b05a10` | Alert |

### 1.5 Elevation (Glassmorphism)

| Level | Usage | CSS Rule |
|---|---|---|
| `--glass-1` | Score card, hero surfaces | `background: rgba(16,163,154,.07); backdrop-filter: blur(16px); border: 1px solid rgba(16,163,154,.2)` |
| `--glass-2` | Modal bottom sheets | `background: rgba(13,34,36,.92); backdrop-filter: blur(24px)` |
| `--shadow-card` | Standard card | `box-shadow: 0 4px 20px rgba(0,0,0,.3)` |
| `--shadow-fab` | Gold FAB | `box-shadow: 0 6px 24px rgba(212,168,50,.4)` |

### 1.6 Micro-Animations

| Animation | Trigger | Spec |
|---|---|---|
| Score gauge fill | Screen load | `stroke-dashoffset` ease-out 1.2s delay 0.3s |
| Before→After numbers | Candidate selection | Counter animation 0.6s ease |
| Progress bar fill | View shown | Width transition 0.8s ease-out |
| Screen transition | Tab / navigate | Slide + fade 0.25s ease |
| FAB pulse | Idle after 2s | Gold glow keyframe 2s infinite |
| Alert shake | Concentration breach | `@keyframes shake` 0.4s |
| Card hover | Mouse over | `transform: translateY(-2px)` 0.15s |
| Theme switch | Toggle | Color `transition: 0.3s` on `:root` |

---

## 2. Component Library

### 2.1 Persistent Components (used across all screens)

#### Bottom Tab Bar (5-tab RTL-mirrored)
- Tabs (RTL order): **المزيد · رؤى · ⚖ (FAB) · المحفظة · الرئيسية**
- Center FAB: 48×48px gold circle, scales up 10% on press, `box-shadow: --shadow-fab`
- Active tab: teal color + 2px teal underline dot
- Inactive: `--text-secondary` color

#### Top App Bar
- Right (RTL): Screen title in `--text-heading`, Arabic
- Left (RTL): Icon actions (Bell 🔔 / Search 🔍 / Back ‹)
- `border-bottom: 1px solid --border`

#### Bottom Sheet / Modal
- Slides up from bottom with handle bar
- `--glass-2` background, `--radius-lg` top corners
- Dismiss on backdrop tap or swipe down

#### Price Freshness Chip
- Every price display shows: `• ١٥ دقيقة تأخير` in orange chip
- Required: FR-12 compliance

#### "Analysis, not advice" Disclaimer Banner
- Shown on Opportunity Engine results and Candidate Detail
- Arabic: `"هذا تحليل لمدخلاتك — وليس نصيحة استثمارية"`
- Small, subtle, persistent — not dismissible

#### "Why? / لماذا؟" Explainer Button
- Tappable `?` icon on every metric, score, sub-score, and alert
- Opens bottom sheet with plain-Arabic explanation + EN toggle

---

### 2.2 Data Display Components

| Component | Description |
|---|---|
| **Score Gauge** | SVG arc, 0–100, animated fill, band label (متوازن/متركّز/منتظم) |
| **Allocation Donut** | CSS conic-gradient donut with legend |
| **Progress Bar (pill)** | Height 8px, teal fill, warning fill for alerts |
| **Before→After Row** | `72 → 76 ▲+4` with color coding |
| **Holding Row** | Avatar + Name + Sector + Avg Cost + Weight% + Delta |
| **Lot Row** | Date + Shares + Price + Subtotal |
| **Opportunity Card** | Rank badge + Name + Impact score + Bar + Rationale text |
| **Concentration Alert Banner** | Warning color, icon, Arabic text, tappable → Holding detail |
| **Goal Progress Card** | Goal name + target + progress % + SAR gap |
| **Dividend Row** | Stock + Ex-date + Amount + Yield-on-cost |

---

### 2.3 Input Components

| Component | Description |
|---|---|
| **Search Field** | Tadawul ticker search, Arabic placeholder |
| **Number Input** | SAR amount with numpad (custom) |
| **Date Picker** | Hijri + Gregorian dual display |
| **Numeral Toggle** | Eastern ٠١٢٣ ↔ Western 0123 |
| **Segmented Control** | 2–3 options (e.g., By Holding / By Sector / Watchlist) |
| **Toggle Switch** | On/Off (Dark mode, Hijri dates, notifications) |
| **Candidate Chip** | Holdings + Watchlist checkboxes in Opportunity Engine |

---

## 3. Navigation Model

### 3.1 Architecture
```
Auth Flow (pre-shell)
  └─ Splash → Onboarding (3 slides) → Profile Setup

App Shell (5-tab persistent bottom bar)
  ├─ Tab 1: Dashboard (الرئيسية)
  ├─ Tab 2: Holdings (المحفظة)
  │           ├─ Holding List (segmented: By Holding / By Sector / Watchlist)
  │           └─ → Holding Detail (stack push)
  ├─ Tab 3: Opportunity Engine FAB (الفرص)  ← CENTER GOLD FAB
  │           ├─ Amount Entry
  │           ├─ Ranked Results
  │           └─ → Candidate Detail (stack push)
  ├─ Tab 4: Insights (رؤى)
  │           └─ Score Breakdown + Explainer sheets
  └─ Tab 5: More (المزيد)
              ├─ Transactions (العمليات) → Add Transaction (modal)
              ├─ Dividend Center (مركز التوزيعات)
              ├─ Goals (الأهداف)
              └─ Settings (الإعدادات)
```

### 3.2 Screen Transitions
| Type | Used For |
|---|---|
| Tab Switch | Between 5 tabs (fade) |
| Stack Push | Holding List → Holding Detail, Results → Candidate Detail |
| Modal Sheet | Add Transaction, Explainer "Why?", Settings sections |
| Overlay | Splash → Onboarding |

### 3.3 Deep-Links (tap-to-navigate)
| Source | Action | Destination |
|---|---|---|
| Dashboard Score Card | Tap | Insights Score Breakdown |
| Dashboard Alert Banner | Tap | Holding Detail (filtered to that holding) |
| Dashboard "Plan Allocation" CTA | Tap | Opportunity Engine Amount Entry |
| Holding Detail "Model adding to this" | Tap | Opportunity Engine (pre-selected ticker) |
| Holding Detail "View lots" | Tap | Transactions (filtered) |
| Opportunity Candidate Detail "Why?" | Tap | Explainer Sheet |
| Insights sub-score | Tap | Explainer Sheet |

---

## 4. Screens — Full Specifications

### S1 — Splash (الشاشة الترحيبية)
- Full-screen dark gradient: `#060f10 → #0d2e32`
- Animated gold scale icon ⚖ (CSS keyframe glow pulse)
- Arabic: `ميزان` in large gold display type
- Tagline: `"رفيقك في اتخاذ قرارات التوزيع بثقة"`
- Language chip: `العربية` (active) / `English`
- CTA: `ابدأ الآن` gold button → Onboarding

### S2 — Onboarding (التهيئة)
- 3-slide horizontal carousel with dot indicator
- Slide 1: "أين يذهب الريال التالي؟" — illustration of the allocation dilemma
- Slide 2: Opportunity Engine concept — ranked impact preview
- Slide 3: Profile setup — experience level picker (مبتدئ / متوسط / متقدم) + risk persona (conservative/balanced/growth)
- Skip button top-right (RTL: top-left)
- CTA: `التالي` → `ابدأ` on last slide → Dashboard

### S3 — Dashboard (الرئيسية)
- **Top App Bar**: `ميزان` title + 🔔 notifications bell
- **Mizan Score Card**: Glass surface, SVG arc gauge, score `72`, band `متوازن`, `▲ في صحة جيدة` — tappable → Insights
- **Concentration Alert Banner**: Warning color, `⚠ أرامكو تشكّل ٢٨٪ — أعلى من حدّ ٢٥٪` — tappable → Holding Detail
- **Allocation Donut**: CSS conic-gradient with 4-sector legend (Energy/Banks/Petrochem/Retail)
- **"Plan Allocation" CTA**: Gold button `⚖ خطّط استثمارك` → Opportunity Engine
- **Quick Stats Row**: Total value `١٤٢٫٥٠٠ ر.س`, Holdings count `٦`, Score trend `▲+٢ هذا الشهر`
- **Bottom Tab Bar** (persistent)

### S4 — Holdings (المحفظة)
- **Segmented Control**: `حسب الاستثمار` (active) / `حسب القطاع` / `قائمة المراقبة`
- **Total Portfolio Value**: `١٤٢٫٥٠٠ ر.س` with price delay chip
- **Holdings List**: Each row shows Holding Row component (name-AR/EN, avg cost, weight%, delta)
- **Concentration Warning**: Inline warning on holdings >25%
- **+ Add Holding** ghost button at bottom → Add Transaction modal
- **Watchlist tab**: Stocks in watchlist as candidates, "Use as candidate" action

### S5 — Holding Details (تفاصيل الاستثمار)
- **Back chevron** (RTL: left-pointing but on the right side of screen)
- **Header**: Company name AR + ticker + sector chip
- **Stats Card**: Current price + freshness chip + Avg cost + Weight% + Shares held
- **Lot History**: List of lots (date Hijri/Gregorian + shares + price + subtotal)
- **"View all transactions"** ghost button → Transactions (filtered)
- **"Model adding to this"** gold button → Opportunity Engine (pre-selected)
- **"Why?" explainer** on avg cost metric

### S6 — Transactions (العمليات)
- **Filter chips**: All / by Holding / by Date range
- **Transaction list**: Chronological lot rows with edit/delete swipe actions
- **+ Add Transaction** FAB (secondary, teal) or header action

### S7 — Add Transaction (إضافة عملية)
- Bottom sheet / full modal
- **Search Field**: Tadawul ticker search (Arabic company name + ticker)
- **Shares input**: Custom numpad
- **Price per share (SAR)**: With live "New avg cost will be X → Y" preview
- **Date**: Dual Hijri/Gregorian date picker
- **Live Preview Card**: "متوسط التكلفة الجديد: ٢٨.٤٠ ← ٢٨.٣١"
- **Save button**: Triggers full re-computation of Mizan Score + all derived metrics

### S8 — Opportunity Engine (محرك الفرص)

#### S8a — Amount Entry
- Screen title: `محرك الفرص`
- "?" explainer button (top RTL-left) → "What is this?" bottom sheet
- Centered SAR amount display (large numeral, `Outfit` font)
- Custom number pad
- Candidate toggles: `استثماراتي ✓` `قائمة المراقبة ✓`
- Analyse CTA: `⚖ حلّل خياراتك` (gold button)

#### S8b — Ranked Results
- **Disclaimer banner**: `"هذا تحليل لمدخلاتك — وليس نصيحة استثمارية"` (always visible, small)
- **Amount header**: `٥٫٠٠٠ ر.س` with edit icon
- **Ranked Opportunity Cards** (sorted by Impact score):
  - Rank badge + Company name + Opportunity Impact score (0-10)
  - One-line Arabic rationale: e.g., `"يحسّن التوازن ويخفض التركّز"` 
  - Progress bar (teal for positive impact, orange for negative)
  - Score delta preview: `٧٢ → ٧٦`
  - Tappable → Candidate Detail
- **Neutral Baseline Card** (always last, dashed border): `"التوزيع المتساوي — خيار محايد"` ← FR-09 compliance
- Candidates with negative impact show warning color + `⚠ يزيد التركّز`

#### S8c — Candidate Detail (before→after)
- **Mizan Score Before→After**: Large animated `72 → 76 ▲+4`
- **Metrics Table**: Avg cost, Weight, Concentration — each with before/after
- **Plain-Arabic Rationale Card**: Full-paragraph explanation (teal-tinted background)
- **"Why this impact? / لماذا هذا الأثر؟"** button → Explainer sheet
- **"Record as transaction"** ghost button → Add Transaction (prefilled)
- **Disclaimer** persistent at bottom

### S9 — Dividend Center (مركز التوزيعات)
- **Segmented**: `التقويم` / `حسب الاستثمار` / `المستلمة`
- **Calendar view**: Month grid, highlighted ex-dates with gold dots
- **Upcoming dividends list**: Stock + ex-date (Hijri/Gregorian) + estimated amount + yield-on-cost
- **Received total**: `إجمالي الأرباح المستلمة: ٣٫٢٠٠ ر.س`
- Phase label chip on screen: `قريباً — المرحلة ٣` (since this is Phase 3 per PRD)

### S10 — Goals (الأهداف)
- **Goals list**: Each card shows goal name + target SAR + current value + % progress bar + SAR gap
- **Sample goals**: "تعليم الأبناء", "التقاعد", "الطوارئ"
- **"Contribute toward goal"** CTA → Opportunity Engine (rebalance-by-buying mode)
- Phase label chip: `قريباً — المرحلة ٢`
- **+ Add Goal** button → Create Goal modal (name + target amount + target date + target weights)

### S11 — Insights (رؤى ومؤشر ميزان)
- **Overall Score**: Large SVG gauge (animated), score number, band label with Arabic description
- **"What is this score?" explainer button**
- **4 Sub-score breakdown cards** — each with:
  - Sub-score name (AR + EN)
  - Score value `68`
  - Progress bar
  - One-line Arabic description
  - Tappable "?" → explainer sheet
- **Sub-scores**: التنويع (Diversification 68) · ضبط التركّز (Concentration 61) · التوازن مع الهدف (Balance vs Target 80) · صحة التكلفة (Cost Health 77)
- **"How to improve this score"** section at bottom
- **Allocation Analytics**: Sector breakdown bar chart

### S12 — Settings (الإعدادات)
- **Profile section**: Name, phone (masked), Experience level
- **Appearance**: Dark / Light theme toggle
- **Language & Locale**:
  - Language: العربية / English
  - Numeral style: عربي-شرقي ٠١٢٣ / عربي-غربي 0123 (toggle)
  - Calendar: هجري + ميلادي / ميلادي فقط
- **Concentration Thresholds**: Holding limit (default 25%) + Sector limit (default 40%) — sliders
- **Score Weights**: Sliders for 4 sub-score weights (transparency per PRD §16)
- **Notifications**: Monthly allocation reminder toggle
- **Privacy & Data**: PDPL notice, Export data, Delete account
- **About / Disclaimers / Methodology**: Full methodology per FR-22 (opens bottom sheet with full explanation of Mizan Score formula)
- **Version / Legal footer**

---

## 5. Design Explorer Sidebar (Left Panel)

The sidebar is the design-system documentation panel:

| Section | Content |
|---|---|
| **Overview** | App brief, language, navigation model |
| **Colors** | Both mode palettes with hex swatches and semantic tokens |
| **Typography** | All font scales, rendered in Arabic + EN |
| **Spacing** | Visual spacing grid |
| **Components** | Live rendered component library (all 2.1–2.3 components) |
| **Screens** | Clickable screen navigator (all 12 screens) |
| **Controls** | Dark/Light toggle, RTL/LTR toggle (RTL default) |

---

## 6. Interactive State (JavaScript)

The JS layer maintains a live state object:

```js
state = {
  theme: 'dark',          // 'dark' | 'light'
  dir: 'rtl',             // 'rtl' | 'ltr'
  numerals: 'eastern',    // 'eastern' | 'western'
  calendar: 'hijri',      // 'hijri' | 'gregorian'
  holdings: [ ... ],      // array of {ticker, nameAR, nameEN, sector, lots[]}
  watchlist: [ ... ],
  goals: [ ... ],
  dividends: [ ... ],
  thresholds: { holding: 25, sector: 40 },
  scoreWeights: { diversification: 0.35, concentration: 0.30, balance: 0.20, cost: 0.15 }
}
```

### Derived Computations (real-time):
- **Avg Cost** per holding = `Σ(shares × price) / Σ(shares)`
- **Portfolio Weight** = `(holdings × current_price) / total_portfolio_value`
- **Mizan Score** = weighted composite of 4 sub-scores
- **Opportunity Impact** per candidate = composite formula (§15.3 of PRD)
- **Before→After** on any new lot: instant recalculation on input change

---

## 7. Open Questions

> [!IMPORTANT]
> **Q1 — Should the Opportunity Engine show live computed rankings?**  
> Given it's a static prototype (no real Tadawul prices), I will use realistic mock prices (e.g., Aramco 31.20, STC 84.5, SABIC 90.10) that are fixed but clearly labeled as demo data. Should this be noted on the UI as `"بيانات تجريبية"` or presented as realistic?

> [!IMPORTANT]
> **Q2 — Onboarding: should it be skippable in the prototype?**  
> The PRD marks onboarding as SHOULD (not MUST). In the prototype I'll include a visible "تخطي" (Skip) button on every slide. Confirm if you want the onboarding flow locked (no skip) for demo purposes.

> [!NOTE]
> **Q3 — Dividend Center and Goals are Phase 3/2 features per the PRD**  
> I will render them as complete screens but with a subtle `"قريباً"` (Coming soon) phase chip visible in the corner, matching what the wireframes indicated. The screens will still be fully interactive.

---

## 8. Verification Plan

| Check | Method |
|---|---|
| All 12 screens render correctly | Manual navigation through sidebar + tab bar |
| RTL layout mirrors completely | Toggle RTL/LTR in sidebar, verify all elements flip |
| Dark and Light mode | Toggle theme, verify all semantic tokens apply |
| Mizan Score updates on Add Transaction | Add a test transaction, verify Score card + sub-scores change |
| Opportunity Engine rankings compute | Enter SAR amount, verify candidate cards appear ranked with before→after |
| Price freshness chip present | Verify visible on all price displays in Holdings + Opportunity |
| Disclaimer visible in Opportunity | Verify "not advice" banner persistent in S8b + S8c |
| "Why?" sheets open | Tap every `?` explainer, verify bottom sheet content in Arabic |
| Baseline "split evenly" option present | Verify last card in Opportunity Results is always the neutral baseline |
| Eastern numerals toggle | Toggle in Settings, verify all number displays switch to ٠١٢٣ |
| Deep-link navigation works | Tap Score card → Insights, Alert → Holding Detail, etc. |
| Mobile frame looks premium | Visual check — no plain/basic styling anywhere |
