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

    // Total closed trade stats
    const closedSummary = await db
      .select({
        totalTrades: sql<number>`COUNT(*)`,
        totalProfit: sql<number>`SUM(profit)`,
        winCount: sql<number>`SUM(CASE WHEN profit > 0 THEN 1 ELSE 0 END)`,
        lossCount: sql<number>`SUM(CASE WHEN profit < 0 THEN 1 ELSE 0 END)`,
        avgProfit: sql<number>`AVG(profit)`,
        bestTrade: sql<number>`MAX(profit)`,
        worstTrade: sql<number>`MIN(profit)`,
      })
      .from(trades)
      .where(eq(trades.status, "closed"));

    // Open positions count
    const openCount = await db
      .select({ count: sql<number>`COUNT(*)` })
      .from(trades)
      .where(eq(trades.status, "open"));

    // Balance history (last 50 snapshots)
    const balanceHistory = await db
      .select({
        balance: eaStats.balance,
        equity: eaStats.equity,
        recordedAt: eaStats.recordedAt,
      })
      .from(eaStats)
      .orderBy(desc(eaStats.createdAt))
      .limit(50);

    const summary = closedSummary[0];
    const winRate =
      summary.totalTrades > 0
        ? ((summary.winCount / summary.totalTrades) * 100).toFixed(1)
        : "0.0";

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
      },
      balanceHistory: balanceHistory.reverse(),
    });
  } catch (err) {
    console.error("Stats fetch error:", err);
    return NextResponse.json({ error: "Internal server error" }, { status: 500 });
  }
}
