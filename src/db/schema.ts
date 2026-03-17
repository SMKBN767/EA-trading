import { sqliteTable, text, integer, real } from "drizzle-orm/sqlite-core";

export const trades = sqliteTable("trades", {
  id: integer("id").primaryKey({ autoIncrement: true }),
  ticket: integer("ticket"),
  symbol: text("symbol").notNull(),
  direction: text("direction").notNull(), // BUY | SELL
  lots: real("lots").notNull(),
  openPrice: real("open_price").notNull(),
  closePrice: real("close_price"),
  sl: real("sl"),
  tp: real("tp"),
  profit: real("profit"),
  status: text("status").notNull().default("open"), // open | closed
  magic: integer("magic"),
  openTime: text("open_time").notNull(),
  closeTime: text("close_time"),
  createdAt: integer("created_at", { mode: "timestamp" }).$defaultFn(() => new Date()),
});

export const eaEvents = sqliteTable("ea_events", {
  id: integer("id").primaryKey({ autoIncrement: true }),
  event: text("event").notNull(),
  symbol: text("symbol"),
  payload: text("payload").notNull(), // raw JSON string
  createdAt: integer("created_at", { mode: "timestamp" }).$defaultFn(() => new Date()),
});

export const eaStats = sqliteTable("ea_stats", {
  id: integer("id").primaryKey({ autoIncrement: true }),
  symbol: text("symbol"),
  balance: real("balance"),
  equity: real("equity"),
  profit: real("profit"),
  margin: real("margin"),
  freeMargin: real("free_margin"),
  openPositions: integer("open_positions"),
  recordedAt: text("recorded_at"),
  createdAt: integer("created_at", { mode: "timestamp" }).$defaultFn(() => new Date()),
});
