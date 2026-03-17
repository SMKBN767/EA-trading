import { NextRequest, NextResponse } from "next/server";
import { db } from "@/db";
import { trades, eaEvents, eaStats } from "@/db/schema";
import { eq, and } from "drizzle-orm";

export async function POST(req: NextRequest) {
  try {
    const body = await req.json();
    const { event, symbol, direction, price, sl, tp, lots, profit, ticket, magic, time } = body;

    // Log every event
    await db.insert(eaEvents).values({
      event: event ?? "unknown",
      symbol: symbol ?? null,
      payload: JSON.stringify(body),
    });

    // Handle specific events
    switch (event) {
      case "trade_opened": {
        await db.insert(trades).values({
          ticket: ticket ?? null,
          symbol: symbol ?? "UNKNOWN",
          direction: direction ?? "BUY",
          lots: lots ?? 0,
          openPrice: price ?? 0,
          sl: sl ?? null,
          tp: tp ?? null,
          status: "open",
          magic: magic ?? null,
          openTime: time ?? new Date().toISOString(),
        });
        break;
      }

      case "trade_closed": {
        // Try to find the open trade by ticket or by symbol+direction
        if (ticket) {
          await db
            .update(trades)
            .set({
              closePrice: price ?? null,
              profit: profit ?? null,
              status: "closed",
              closeTime: time ?? new Date().toISOString(),
            })
            .where(and(eq(trades.ticket, ticket), eq(trades.status, "open")));
        } else {
          // Fallback: update by symbol + direction + open status (most recent)
          const openTrade = await db
            .select()
            .from(trades)
            .where(
              and(
                eq(trades.symbol, symbol ?? ""),
                eq(trades.direction, direction ?? ""),
                eq(trades.status, "open")
              )
            )
            .limit(1);

          if (openTrade.length > 0) {
            await db
              .update(trades)
              .set({
                closePrice: price ?? null,
                profit: profit ?? null,
                status: "closed",
                closeTime: time ?? new Date().toISOString(),
              })
              .where(eq(trades.id, openTrade[0].id));
          }
        }
        break;
      }

      case "stats_update": {
        await db.insert(eaStats).values({
          symbol: symbol ?? null,
          balance: body.balance ?? null,
          equity: body.equity ?? null,
          profit: body.profit ?? null,
          margin: body.margin ?? null,
          freeMargin: body.freeMargin ?? null,
          openPositions: body.openPositions ?? null,
          recordedAt: time ?? new Date().toISOString(),
        });
        break;
      }

      default:
        // Just log the event, already done above
        break;
    }

    return NextResponse.json({ ok: true, event });
  } catch (err) {
    console.error("EA event error:", err);
    return NextResponse.json({ error: "Internal server error" }, { status: 500 });
  }
}
