import { NextResponse } from "next/server";
import { db } from "@/db";
import { eaStats, trades } from "@/db/schema";
import { eq, desc, sql } from "drizzle-orm";

export async function GET() {
  try {
    // Latest stats snapshot
    const latestStats = await db
      .select()
      .from(eaStats)
      .orderBy(desc(eaStats.createdAt))
      .limit(1);

    // All closed trades for advanced metrics
    const closedTrades = await db
      .select({
        profit: trades.profit,
      })
      .from(trades)
      .where(eq(trades.status, "closed"))
      .orderBy(trades.createdAt);

    // Basic aggregates
    const closedSummary = await db
      .select({
        totalTrades: sql<number>`COUNT(*)`,
        totalProfit: sql<number>`SUM(profit)`,
        winCount: sql<number>`SUM(CASE WHEN profit > 0 THEN 1 ELSE 0 END)`,
        lossCount: sql<number>`SUM(CASE WHEN profit < 0 THEN 1 ELSE 0 END)`,
        avgProfit: sql<number>`AVG(profit)`,
        bestTrade: sql<number>`MAX(profit)`,
        worstTrade: sql<number>`MIN(profit)`,
        grossProfit: sql<number>`SUM(CASE WHEN profit > 0 THEN profit ELSE 0 END)`,
        grossLoss: sql<number>`SUM(CASE WHEN profit < 0 THEN ABS(profit) ELSE 0 END)`,
      })
      .from(trades)
      .where(eq(trades.status, "closed"));

    // Open positions count
    const openCount = await db
      .select({ count: sql<number>`COUNT(*)` })
      .from(trades)
      .where(eq(trades.status, "open"));

    // Balance history (last 100 snapshots)
    const balanceHistory = await db
      .select({
        balance: eaStats.balance,
        equity: eaStats.equity,
        recordedAt: eaStats.recordedAt,
      })
      .from(eaStats)
      .orderBy(desc(eaStats.createdAt))
      .limit(100);

    const summary = closedSummary[0];

    const winRate =
      summary.totalTrades > 0
        ? ((summary.winCount / summary.totalTrades) * 100).toFixed(1)
        : "0.0";

    // Profit factor = gross profit / gross loss
    const profitFactor =
      summary.grossLoss > 0
        ? (summary.grossProfit / summary.grossLoss).toFixed(2)
        : summary.grossProfit > 0
        ? "∞"
        : "0.00";

    // Max drawdown from equity curve (balance history)
    const history = [...balanceHistory].reverse();
    let maxDrawdown = 0;
    let peak = 0;
    for (const point of history) {
      const bal = point.balance ?? 0;
      if (bal > peak) peak = bal;
      const dd = peak > 0 ? ((peak - bal) / peak) * 100 : 0;
      if (dd > maxDrawdown) maxDrawdown = dd;
    }

    // Consecutive wins / losses from trade list
    const profits = closedTrades.map((t) => t.profit ?? 0);
    let maxConsecWins = 0;
    let maxConsecLosses = 0;
    let curConsecWins = 0;
    let curConsecLosses = 0;
    for (const p of profits) {
      if (p > 0) {
        curConsecWins++;
        curConsecLosses = 0;
        if (curConsecWins > maxConsecWins) maxConsecWins = curConsecWins;
      } else if (p < 0) {
        curConsecLosses++;
        curConsecWins = 0;
        if (curConsecLosses > maxConsecLosses) maxConsecLosses = curConsecLosses;
      }
    }

    // Average risk/reward (avg win / avg loss magnitude)
    const avgWin =
      summary.winCount > 0 ? summary.grossProfit / summary.winCount : 0;
    const avgLoss =
      summary.lossCount > 0 ? summary.grossLoss / summary.lossCount : 0;
    const avgRR = avgLoss > 0 ? (avgWin / avgLoss).toFixed(2) : "0.00";

    // Expectancy per trade = (winRate * avgWin) - (lossRate * avgLoss)
    const winRateDecimal = summary.totalTrades > 0 ? summary.winCount / summary.totalTrades : 0;
    const expectancy = (winRateDecimal * avgWin - (1 - winRateDecimal) * avgLoss).toFixed(2);

    return NextResponse.json({
      liveStats: latestStats[0] ?? null,
      summary: {
        totalTrades: summary.totalTrades ?? 0,
        totalProfit: summary.totalProfit ?? 0,
        winCount: summary.winCount ?? 0,
        lossCount: summary.lossCount ?? 0,
        winRate,
        avgProfit: summary.avgProfit ?? 0,
        bestTrade: summary.bestTrade ?? 0,
        worstTrade: summary.worstTrade ?? 0,
        openPositions: openCount[0]?.count ?? 0,
        profitFactor,
        maxDrawdown: maxDrawdown.toFixed(2),
        maxConsecWins,
        maxConsecLosses,
        avgRR,
        expectancy,
        grossProfit: summary.grossProfit ?? 0,
        grossLoss: summary.grossLoss ?? 0,
      },
      balanceHistory: history,
    });
  } catch (err) {
    console.error("Stats fetch error:", err);
    return NextResponse.json({ error: "Internal server error" }, { status: 500 });
  }
}
