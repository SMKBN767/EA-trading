import { NextRequest, NextResponse } from "next/server";
import { db } from "@/db";
import { trades } from "@/db/schema";
import { eq, desc } from "drizzle-orm";

export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const status = searchParams.get("status"); // open | closed | all

    let query = db.select().from(trades).orderBy(desc(trades.createdAt));

    let results;
    if (status === "open") {
      results = await db
        .select()
        .from(trades)
        .where(eq(trades.status, "open"))
        .orderBy(desc(trades.createdAt));
    } else if (status === "closed") {
      results = await db
        .select()
        .from(trades)
        .where(eq(trades.status, "closed"))
        .orderBy(desc(trades.createdAt))
        .limit(100);
    } else {
      results = await query.limit(200);
    }

    return NextResponse.json({ trades: results });
  } catch (err) {
    console.error("Trades fetch error:", err);
    return NextResponse.json({ error: "Internal server error" }, { status: 500 });
  }
}
