"use client";

import { useEffect, useState, useCallback } from "react";
import {
  LineChart,
  Line,
  XAxis,
  YAxis,
  CartesianGrid,
  Tooltip,
  ResponsiveContainer,
  ReferenceLine,
} from "recharts";

// ---- Types ----
interface LiveStats {
  symbol: string;
  balance: number;
  equity: number;
  profit: number;
  margin: number;
  freeMargin: number;
  openPositions: number;
  recordedAt: string;
}

interface Summary {
  totalTrades: number;
  totalProfit: number;
  winCount: number;
  lossCount: number;
  winRate: string;
  avgProfit: number;
  bestTrade: number;
  worstTrade: number;
  openPositions: number;
}

interface BalancePoint {
  balance: number;
  equity: number;
  recordedAt: string;
}

interface Trade {
  id: number;
  ticket: number | null;
  symbol: string;
  direction: string;
  lots: number;
  openPrice: number;
  closePrice: number | null;
  sl: number | null;
  tp: number | null;
  profit: number | null;
  status: string;
  openTime: string;
  closeTime: string | null;
}

// ---- Stat Card ----
function StatCard({
  label,
  value,
  sub,
  color,
}: {
  label: string;
  value: string;
  sub?: string;
  color?: string;
}) {
  return (
    <div className="bg-neutral-800 rounded-xl p-4 flex flex-col gap-1 min-w-0">
      <span className="text-neutral-400 text-xs uppercase tracking-widest font-mono">
        {label}
      </span>
      <span
        className={`text-2xl font-bold font-mono truncate ${color ?? "text-white"}`}
      >
        {value}
      </span>
      {sub && <span className="text-neutral-500 text-xs font-mono">{sub}</span>}
    </div>
  );
}

// ---- Profit Badge ----
function ProfitBadge({ value }: { value: number | null }) {
  if (value === null) return <span className="text-neutral-500">—</span>;
  const isPos = value >= 0;
  return (
    <span
      className={`font-mono font-semibold ${isPos ? "text-emerald-400" : "text-rose-400"}`}
    >
      {isPos ? "+" : ""}
      {value.toFixed(2)}
    </span>
  );
}

// ---- Direction Badge ----
function DirectionBadge({ dir }: { dir: string }) {
  return (
    <span
      className={`px-2 py-0.5 rounded text-xs font-bold font-mono ${
        dir === "BUY"
          ? "bg-emerald-900 text-emerald-300"
          : "bg-rose-900 text-rose-300"
      }`}
    >
      {dir}
    </span>
  );
}

// ---- Status Badge ----
function StatusBadge({ status }: { status: string }) {
  return (
    <span
      className={`px-2 py-0.5 rounded text-xs font-bold font-mono ${
        status === "open"
          ? "bg-blue-900 text-blue-300"
          : "bg-neutral-700 text-neutral-400"
      }`}
    >
      {status}
    </span>
  );
}

// ---- Main Dashboard ----
export default function Dashboard() {
  const [liveStats, setLiveStats] = useState<LiveStats | null>(null);
  const [summary, setSummary] = useState<Summary | null>(null);
  const [balanceHistory, setBalanceHistory] = useState<BalancePoint[]>([]);
  const [openTrades, setOpenTrades] = useState<Trade[]>([]);
  const [closedTrades, setClosedTrades] = useState<Trade[]>([]);
  const [activeTab, setActiveTab] = useState<"open" | "history">("open");
  const [lastUpdated, setLastUpdated] = useState<string>("");
  const [isConnected, setIsConnected] = useState(false);

  const fetchData = useCallback(async () => {
    try {
      const [statsRes, openRes, closedRes] = await Promise.all([
        fetch("/api/ea/stats"),
        fetch("/api/ea/trades?status=open"),
        fetch("/api/ea/trades?status=closed"),
      ]);

      if (statsRes.ok) {
        const data = await statsRes.json();
        setLiveStats(data.liveStats);
        setSummary(data.summary);
        setBalanceHistory(data.balanceHistory ?? []);
        setIsConnected(!!data.liveStats);
      }

      if (openRes.ok) {
        const data = await openRes.json();
        setOpenTrades(data.trades ?? []);
      }

      if (closedRes.ok) {
        const data = await closedRes.json();
        setClosedTrades(data.trades ?? []);
      }

      setLastUpdated(new Date().toLocaleTimeString());
    } catch {
      setIsConnected(false);
    }
  }, []);

  useEffect(() => {
    const run = () => { void fetchData(); };
    run();
    const interval = setInterval(run, 5000);
    return () => clearInterval(interval);
  }, [fetchData]);

  const fmt = (n: number | null | undefined, decimals = 2) =>
    n !== null && n !== undefined ? n.toFixed(decimals) : "—";

  return (
    <div className="min-h-screen bg-neutral-900 text-white font-mono">
      {/* Header */}
      <header className="border-b border-neutral-800 px-6 py-4 flex items-center justify-between">
        <div className="flex items-center gap-3">
          <div className="w-8 h-8 bg-emerald-500 rounded-lg flex items-center justify-center text-black font-bold text-sm">
            AT
          </div>
          <div>
            <h1 className="text-white font-bold text-lg leading-none">
              AutoTrader Dashboard
            </h1>
            <span className="text-neutral-500 text-xs">
              MT5 Expert Advisor Monitor
            </span>
          </div>
        </div>
        <div className="flex items-center gap-4">
          {liveStats && (
            <span className="text-neutral-400 text-xs">
              {liveStats.symbol}
            </span>
          )}
          <div className="flex items-center gap-2">
            <div
              className={`w-2 h-2 rounded-full ${isConnected ? "bg-emerald-500 animate-pulse" : "bg-neutral-600"}`}
            />
            <span
              className={`text-xs ${isConnected ? "text-emerald-400" : "text-neutral-500"}`}
            >
              {isConnected ? "EA Connected" : "Waiting for EA"}
            </span>
          </div>
          <span className="text-neutral-600 text-xs">
            {lastUpdated ? `Updated ${lastUpdated}` : ""}
          </span>
        </div>
      </header>

      <main className="px-6 py-6 space-y-6 max-w-screen-2xl mx-auto">
        {/* Live Account Stats */}
        <section>
          <h2 className="text-neutral-400 text-xs uppercase tracking-widest mb-3">
            Account Overview
          </h2>
          <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
            <StatCard
              label="Balance"
              value={`$${fmt(liveStats?.balance)}`}
              color="text-white"
            />
            <StatCard
              label="Equity"
              value={`$${fmt(liveStats?.equity)}`}
              color={
                liveStats && liveStats.equity >= liveStats.balance
                  ? "text-emerald-400"
                  : "text-rose-400"
              }
            />
            <StatCard
              label="Floating P&L"
              value={`${liveStats && liveStats.profit >= 0 ? "+" : ""}${fmt(liveStats?.profit)}`}
              color={
                liveStats
                  ? liveStats.profit >= 0
                    ? "text-emerald-400"
                    : "text-rose-400"
                  : "text-white"
              }
            />
            <StatCard
              label="Free Margin"
              value={`$${fmt(liveStats?.freeMargin)}`}
            />
            <StatCard
              label="Open Positions"
              value={String(liveStats?.openPositions ?? summary?.openPositions ?? "—")}
              color="text-blue-400"
            />
            <StatCard
              label="Win Rate"
              value={summary ? `${summary.winRate}%` : "—"}
              sub={
                summary
                  ? `${summary.winCount}W / ${summary.lossCount}L`
                  : undefined
              }
              color={
                summary && parseFloat(summary.winRate) >= 50
                  ? "text-emerald-400"
                  : "text-rose-400"
              }
            />
          </div>
        </section>

        {/* Summary Cards */}
        {summary && (
          <section>
            <h2 className="text-neutral-400 text-xs uppercase tracking-widest mb-3">
              Performance Summary
            </h2>
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              <StatCard
                label="Total Trades"
                value={String(summary.totalTrades)}
              />
              <StatCard
                label="Total P&L"
                value={`${summary.totalProfit >= 0 ? "+" : ""}$${fmt(summary.totalProfit)}`}
                color={
                  summary.totalProfit >= 0
                    ? "text-emerald-400"
                    : "text-rose-400"
                }
              />
              <StatCard
                label="Best Trade"
                value={`+$${fmt(summary.bestTrade)}`}
                color="text-emerald-400"
              />
              <StatCard
                label="Worst Trade"
                value={`$${fmt(summary.worstTrade)}`}
                color="text-rose-400"
              />
            </div>
          </section>
        )}

        {/* Balance / Equity Chart */}
        <section className="bg-neutral-800 rounded-xl p-5">
          <h2 className="text-neutral-400 text-xs uppercase tracking-widest mb-4">
            Balance & Equity History
          </h2>
          {balanceHistory.length > 1 ? (
            <ResponsiveContainer width="100%" height={220}>
              <LineChart
                data={balanceHistory}
                margin={{ top: 4, right: 16, left: 0, bottom: 4 }}
              >
                <CartesianGrid strokeDasharray="3 3" stroke="#2a2a2a" />
                <XAxis
                  dataKey="recordedAt"
                  tick={{ fill: "#6b7280", fontSize: 10 }}
                  tickFormatter={(v) => v?.slice(11, 16) ?? ""}
                />
                <YAxis
                  tick={{ fill: "#6b7280", fontSize: 10 }}
                  tickFormatter={(v) => `$${v}`}
                  width={70}
                />
                <Tooltip
                  contentStyle={{
                    background: "#1f1f1f",
                    border: "1px solid #333",
                    borderRadius: 8,
                    fontSize: 12,
                  }}
                  formatter={(v) => [`$${typeof v === "number" ? v.toFixed(2) : v}`, ""]}
                />
                <ReferenceLine y={0} stroke="#444" />
                <Line
                  type="monotone"
                  dataKey="balance"
                  stroke="#10b981"
                  strokeWidth={2}
                  dot={false}
                  name="Balance"
                />
                <Line
                  type="monotone"
                  dataKey="equity"
                  stroke="#3b82f6"
                  strokeWidth={1.5}
                  dot={false}
                  strokeDasharray="4 2"
                  name="Equity"
                />
              </LineChart>
            </ResponsiveContainer>
          ) : (
            <div className="h-[220px] flex items-center justify-center text-neutral-600 text-sm">
              Waiting for data from EA...
            </div>
          )}
          <div className="flex gap-6 mt-3">
            <div className="flex items-center gap-2">
              <div className="w-4 h-0.5 bg-emerald-500" />
              <span className="text-neutral-400 text-xs">Balance</span>
            </div>
            <div className="flex items-center gap-2">
              <div className="w-4 h-0.5 bg-blue-500 border-dashed" />
              <span className="text-neutral-400 text-xs">Equity</span>
            </div>
          </div>
        </section>

        {/* Trades Table */}
        <section className="bg-neutral-800 rounded-xl overflow-hidden">
          {/* Tabs */}
          <div className="flex border-b border-neutral-700">
            <button
              onClick={() => setActiveTab("open")}
              className={`px-6 py-3 text-sm font-mono font-medium transition-colors ${
                activeTab === "open"
                  ? "text-white border-b-2 border-emerald-500 bg-neutral-750"
                  : "text-neutral-500 hover:text-neutral-300"
              }`}
            >
              Open Positions
              {openTrades.length > 0 && (
                <span className="ml-2 bg-blue-600 text-white text-xs px-1.5 py-0.5 rounded-full">
                  {openTrades.length}
                </span>
              )}
            </button>
            <button
              onClick={() => setActiveTab("history")}
              className={`px-6 py-3 text-sm font-mono font-medium transition-colors ${
                activeTab === "history"
                  ? "text-white border-b-2 border-emerald-500"
                  : "text-neutral-500 hover:text-neutral-300"
              }`}
            >
              Trade History
              {closedTrades.length > 0 && (
                <span className="ml-2 bg-neutral-600 text-neutral-300 text-xs px-1.5 py-0.5 rounded-full">
                  {closedTrades.length}
                </span>
              )}
            </button>
          </div>

          {/* Table */}
          <div className="overflow-x-auto">
            {activeTab === "open" ? (
              openTrades.length === 0 ? (
                <div className="py-12 text-center text-neutral-600 text-sm">
                  No open positions
                </div>
              ) : (
                <table className="w-full text-sm">
                  <thead>
                    <tr className="text-neutral-500 text-xs uppercase border-b border-neutral-700">
                      <th className="px-4 py-3 text-left">Ticket</th>
                      <th className="px-4 py-3 text-left">Symbol</th>
                      <th className="px-4 py-3 text-left">Dir</th>
                      <th className="px-4 py-3 text-right">Lots</th>
                      <th className="px-4 py-3 text-right">Open Price</th>
                      <th className="px-4 py-3 text-right">SL</th>
                      <th className="px-4 py-3 text-right">TP</th>
                      <th className="px-4 py-3 text-left">Opened</th>
                      <th className="px-4 py-3 text-center">Status</th>
                    </tr>
                  </thead>
                  <tbody>
                    {openTrades.map((t) => (
                      <tr
                        key={t.id}
                        className="border-b border-neutral-700/50 hover:bg-neutral-750 transition-colors"
                      >
                        <td className="px-4 py-3 text-neutral-400">
                          {t.ticket ?? "—"}
                        </td>
                        <td className="px-4 py-3 font-semibold">{t.symbol}</td>
                        <td className="px-4 py-3">
                          <DirectionBadge dir={t.direction} />
                        </td>
                        <td className="px-4 py-3 text-right">{t.lots}</td>
                        <td className="px-4 py-3 text-right">
                          {fmt(t.openPrice, 5)}
                        </td>
                        <td className="px-4 py-3 text-right text-rose-400">
                          {fmt(t.sl, 5)}
                        </td>
                        <td className="px-4 py-3 text-right text-emerald-400">
                          {fmt(t.tp, 5)}
                        </td>
                        <td className="px-4 py-3 text-neutral-400 text-xs">
                          {t.openTime}
                        </td>
                        <td className="px-4 py-3 text-center">
                          <StatusBadge status={t.status} />
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )
            ) : closedTrades.length === 0 ? (
              <div className="py-12 text-center text-neutral-600 text-sm">
                No closed trades yet
              </div>
            ) : (
              <table className="w-full text-sm">
                <thead>
                  <tr className="text-neutral-500 text-xs uppercase border-b border-neutral-700">
                    <th className="px-4 py-3 text-left">Ticket</th>
                    <th className="px-4 py-3 text-left">Symbol</th>
                    <th className="px-4 py-3 text-left">Dir</th>
                    <th className="px-4 py-3 text-right">Lots</th>
                    <th className="px-4 py-3 text-right">Open</th>
                    <th className="px-4 py-3 text-right">Close</th>
                    <th className="px-4 py-3 text-right">P&L</th>
                    <th className="px-4 py-3 text-left">Opened</th>
                    <th className="px-4 py-3 text-left">Closed</th>
                  </tr>
                </thead>
                <tbody>
                  {closedTrades.map((t) => (
                    <tr
                      key={t.id}
                      className="border-b border-neutral-700/50 hover:bg-neutral-750 transition-colors"
                    >
                      <td className="px-4 py-3 text-neutral-400">
                        {t.ticket ?? "—"}
                      </td>
                      <td className="px-4 py-3 font-semibold">{t.symbol}</td>
                      <td className="px-4 py-3">
                        <DirectionBadge dir={t.direction} />
                      </td>
                      <td className="px-4 py-3 text-right">{t.lots}</td>
                      <td className="px-4 py-3 text-right">
                        {fmt(t.openPrice, 5)}
                      </td>
                      <td className="px-4 py-3 text-right">
                        {fmt(t.closePrice, 5)}
                      </td>
                      <td className="px-4 py-3 text-right">
                        <ProfitBadge value={t.profit} />
                      </td>
                      <td className="px-4 py-3 text-neutral-400 text-xs">
                        {t.openTime}
                      </td>
                      <td className="px-4 py-3 text-neutral-400 text-xs">
                        {t.closeTime ?? "—"}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
        </section>

        {/* Setup Instructions */}
        <section className="bg-neutral-800/50 border border-neutral-700 rounded-xl p-5">
          <h2 className="text-neutral-300 font-semibold mb-3 text-sm">
            EA Setup Instructions
          </h2>
          <ol className="space-y-2 text-neutral-400 text-xs list-decimal list-inside">
            <li>
              Copy <code className="text-emerald-400 bg-neutral-900 px-1 rounded">mql5/AutoTrader.mq5</code> to your MT5{" "}
              <code className="text-emerald-400 bg-neutral-900 px-1 rounded">Experts/</code> folder
            </li>
            <li>
              Compile in MetaEditor (F7)
            </li>
            <li>
              In MT5 → Tools → Options → Expert Advisors: enable{" "}
              <code className="text-emerald-400 bg-neutral-900 px-1 rounded">Allow WebRequest</code> and add{" "}
              <code className="text-emerald-400 bg-neutral-900 px-1 rounded">http://localhost:3000</code>
            </li>
            <li>
              Attach EA to chart. Set{" "}
              <code className="text-emerald-400 bg-neutral-900 px-1 rounded">DashboardURL = http://localhost:3000</code>{" "}
              in inputs
            </li>
            <li>
              Enable <code className="text-emerald-400 bg-neutral-900 px-1 rounded">AutoTrading</code> button in MT5 toolbar
            </li>
          </ol>
        </section>
      </main>
    </div>
  );
}
