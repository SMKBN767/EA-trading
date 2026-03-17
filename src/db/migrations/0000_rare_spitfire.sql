CREATE TABLE `ea_events` (
	`id` integer PRIMARY KEY AUTOINCREMENT NOT NULL,
	`event` text NOT NULL,
	`symbol` text,
	`payload` text NOT NULL,
	`created_at` integer
);
--> statement-breakpoint
CREATE TABLE `ea_stats` (
	`id` integer PRIMARY KEY AUTOINCREMENT NOT NULL,
	`symbol` text,
	`balance` real,
	`equity` real,
	`profit` real,
	`margin` real,
	`free_margin` real,
	`open_positions` integer,
	`recorded_at` text,
	`created_at` integer
);
--> statement-breakpoint
CREATE TABLE `trades` (
	`id` integer PRIMARY KEY AUTOINCREMENT NOT NULL,
	`ticket` integer,
	`symbol` text NOT NULL,
	`direction` text NOT NULL,
	`lots` real NOT NULL,
	`open_price` real NOT NULL,
	`close_price` real,
	`sl` real,
	`tp` real,
	`profit` real,
	`status` text DEFAULT 'open' NOT NULL,
	`magic` integer,
	`open_time` text NOT NULL,
	`close_time` text,
	`created_at` integer
);
