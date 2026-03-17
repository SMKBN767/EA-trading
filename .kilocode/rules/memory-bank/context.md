# Active Context: AutoTrader MT5 Dashboard

## Current State

**Project Status**: ✅ AutoTrader EA + Dashboard implemented

MT5 Expert Advisor (MQL5) with a Next.js monitoring dashboard. The EA auto-trades using EMA crossover + RSI filter strategy and sends live trade events to the web dashboard via HTTP.

## Recently Completed

- [x] Base Next.js 16 setup with App Router
- [x] TypeScript configuration with strict mode
- [x] Tailwind CSS 4 integration
- [x] ESLint configuration
- [x] Memory bank documentation
- [x] Recipe system for common features
- [x] MQL5 Expert Advisor (`mql5/AutoTrader.mq5`) — EMA crossover + RSI + ATR SL/TP + trailing stop + daily loss limit + HTTP bridge
- [x] SQLite database via Drizzle ORM — `trades`, `eaEvents`, `eaStats` tables
- [x] API routes: `POST /api/ea/event`, `GET /api/ea/trades`, `GET /api/ea/stats`
- [x] Dashboard UI (`src/components/Dashboard.tsx`) — live stats, balance/equity chart (Recharts), open positions table, trade history table, setup instructions
- [x] recharts installed for charting
- [x] **v2.0 AutoTrader EA** — H4 trend filter, MACD confirmation, session filter, tighter RSI zones
- [x] **v2.0 Risk Management** — breakeven stop, 50% partial close at 1:1, consecutive loss pause (3 losses), 2% daily loss limit, max 2 positions
- [x] **v2.0 Dashboard** — Profit Factor, Max Drawdown, Avg R:R, Expectancy, Trade Analytics panel, Gross P/L, Consec wins/losses
- [x] Stats API updated with all advanced metrics

## Current Structure

| File/Directory | Purpose | Status |
|----------------|---------|--------|
| `mql5/AutoTrader.mq5` | MT5 Expert Advisor (MQL5) | ✅ Ready |
| `src/app/page.tsx` | Dashboard home page | ✅ Ready |
| `src/app/layout.tsx` | Root layout | ✅ Ready |
| `src/app/globals.css` | Global styles | ✅ Ready |
| `src/components/Dashboard.tsx` | Main dashboard UI | ✅ Ready |
| `src/app/api/ea/event/route.ts` | EA event receiver | ✅ Ready |
| `src/app/api/ea/trades/route.ts` | Trade list API | ✅ Ready |
| `src/app/api/ea/stats/route.ts` | Stats & summary API | ✅ Ready |
| `src/db/schema.ts` | DB schema (trades, events, stats) | ✅ Ready |
| `src/db/index.ts` | DB client | ✅ Ready |
| `.kilocode/` | AI context & recipes | ✅ Ready |

## EA Strategy Details (v2.0)

- **Entry**: EMA(9) crosses EMA(21) + MACD histogram crossover + H4 EMA(50) trend filter + RSI momentum zone
- **Session filter**: London (07-16) and New York (13-21) only
- **SL/TP**: ATR-based (1.5× ATR for SL, 3.0× ATR for TP)
- **Lot sizing**: Risk % of balance per trade (default 1%)
- **Breakeven stop**: SL moved to entry +2pts when profit reaches 1× ATR
- **Partial close**: 50% of position closed at 1:1 R:R, remainder runs to TP
- **Trailing stop**: ATR-based trailing, only activates after breakeven is set
- **Daily loss limit**: 2% (tightened from 3%)
- **Consecutive loss pause**: Halts after 3 consecutive losses, resets on new day
- **Max positions**: 2 simultaneous (reduced from 3)
- **HTTP bridge**: WebRequest to `POST /api/ea/event` on every trade event and stats tick

## Current Focus

EA v2.0 + Dashboard fully implemented. User needs to:
1. Copy `mql5/AutoTrader.mq5` to MT5 `Experts/` folder
2. Compile in MetaEditor
3. Enable WebRequest in MT5 for `http://localhost:3000`
4. Attach EA to chart, enable key inputs: `HTF_Period=H4`, `EnableMACD=true`, `EnableBreakeven=true`, `EnablePartialClose=true`
5. Enable `AutoTrading` in MT5 toolbar

## Quick Start Guide

### To add a new page:

Create a file at `src/app/[route]/page.tsx`:
```tsx
export default function NewPage() {
  return <div>New page content</div>;
}
```

### To add components:

Create `src/components/` directory and add components:
```tsx
// src/components/ui/Button.tsx
export function Button({ children }: { children: React.ReactNode }) {
  return <button className="px-4 py-2 bg-blue-600 text-white rounded">{children}</button>;
}
```

### To add a database:

Follow `.kilocode/recipes/add-database.md`

### To add API routes:

Create `src/app/api/[route]/route.ts`:
```tsx
import { NextResponse } from "next/server";

export async function GET() {
  return NextResponse.json({ message: "Hello" });
}
```

## Available Recipes

| Recipe | File | Use Case |
|--------|------|----------|
| Add Database | `.kilocode/recipes/add-database.md` | Data persistence with Drizzle + SQLite |

## Pending Improvements

- [ ] Add more recipes (auth, email, etc.)
- [ ] Add example components
- [ ] Add testing setup recipe

## Session History

| Date | Changes |
|------|---------|
| Initial | Template created with base setup |
| 2026-03-17 | AutoTrader EA + MT5 dashboard implemented (MQL5 EA, SQLite DB, API routes, Recharts dashboard) |
| 2026-03-17 | v2.0 profitability overhaul: H4 trend filter, MACD, session filter, breakeven, partial close, consec loss pause, advanced analytics |
