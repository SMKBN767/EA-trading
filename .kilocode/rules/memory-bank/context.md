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

## EA Strategy Details

- **Entry**: EMA(9) crosses EMA(21) with RSI filter (not overbought/oversold)
- **SL/TP**: ATR-based (1.5× ATR for SL, 3.0× ATR for TP)
- **Lot sizing**: Risk % of balance per trade (default 1%)
- **Trailing stop**: ATR-based trailing on every tick (new bar)
- **Daily loss limit**: Stops trading if daily drawdown exceeds configured %
- **Trading hours**: Configurable start/end hour
- **Max positions**: Configurable simultaneous position limit
- **HTTP bridge**: WebRequest to `POST /api/ea/event` on every trade event and stats tick

## Current Focus

EA + Dashboard are fully implemented. User needs to:
1. Copy `mql5/AutoTrader.mq5` to MT5 `Experts/` folder
2. Compile in MetaEditor
3. Enable WebRequest in MT5 for `http://localhost:3000`
4. Attach EA to chart with AutoTrading enabled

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
