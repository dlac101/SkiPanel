// The plugin's side of SkiPanel's Stream Deck link (mod/SkiPanel/Scripts/skipanel/link.lua).
// SkiPanel writes state.json about once a second; the plugin queues sp commands in commands.txt, one per line as
// "<id>\t<command>", and drops lines once state.json's lastId shows SkiPanel has run them.
import { EventEmitter } from "node:events";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import path from "node:path";

export type CommandResult = { id: number; cmd: string; ok?: boolean; text: string };

/** state.json as SkiPanel writes it. Groups are missing when no resort is loaded or a read failed. */
export type GameState = {
	v: number;
	time: number;
	started: number;
	lastId: number;
	loaded: boolean;
	results?: CommandResult[] | Record<string, never>;
	money?: { balance: number; loans: number; loanTotal: number; frozen?: boolean };
	progress?: { level: number; name: string; xp: number; next: number; max: boolean };
	weather?: { type: number; name: string; tempC: number; tempF: number; nextChange: number; heldF?: number; auto?: boolean };
	trails?: { total: number; open: number; closed: number; groomed: number; daylight?: boolean; limited?: number };
	wind?: { calm: boolean; cap: number; mph: number; slowed: number };
	/** Snow report: demand = guest demand it set for this month, month = the game's own for this month. */
	snowreport?: { on: boolean; demand?: number; month?: number; lifts?: number; liftsOpen?: number; fresh?: number };
	lights?: { selected?: string; lit?: number; same?: number };
	blowers?: { selected?: string; covered?: number; same?: number };
	lifts?: { selected?: string; interval?: number; own?: number; wait?: number; same?: number };
	/** The trail open in the trail panel; armed = seconds left to press again, with what would go. */
	demolish?: { selected?: string; same?: number; armed?: number; lights?: number; blowers?: number };
	snow?: { count: number; blowing: number; free: boolean; boost: number };
	staff?: { tireless: boolean; noBreakdowns: boolean; xpFactor: number; restFactor?: number; perBuilding?: number; promotions?: number };
	speed?: { paused: boolean; heldRate?: number };
	guests?: { count: number; happiness?: number; more?: number };
	marketing?: { ticket: number; neutral: number; max: number; demand: number; running: number; left: number; available: number };
	[group: string]: unknown;
};

/** How old state.json may be before SkiPanel counts as gone (game closed or SkiPanel not loaded). */
export const STALE_SECONDS = 5;

type Pending = { id: number; text: string; queuedAt: number; resolve: (result: CommandResult | undefined) => void };

export class SkiPanelLink extends EventEmitter<{ state: [GameState | undefined] }> {
	readonly dir: string;
	private readonly statePath: string;
	private readonly commandsPath: string;
	private readonly tmpPath: string;
	private lastText = "";
	private lastId = 0;
	private pending: Pending[] = [];
	private written = "";
	private timer: NodeJS.Timeout | undefined;
	state: GameState | undefined;

	constructor(dir?: string, private readonly timeoutMs = 6000) {
		super();
		this.dir = dir ?? process.env.SKIPANEL_LINK_DIR ?? path.join(process.env.LOCALAPPDATA ?? ".", "SkiPanel", "link");
		this.statePath = path.join(this.dir, "state.json");
		this.commandsPath = path.join(this.dir, "commands.txt");
		this.tmpPath = path.join(this.dir, "commands.tmp");
	}

	start(intervalMs = 250): void {
		mkdirSync(this.dir, { recursive: true });
		this.timer = setInterval(() => this.poll(), intervalMs);
		this.poll();
	}

	stop(): void {
		if (this.timer) clearInterval(this.timer);
	}

	/** True when SkiPanel wrote state.json within the last few seconds. */
	get online(): boolean {
		return this.state !== undefined && Date.now() / 1000 - this.state.time < STALE_SECONDS;
	}

	/**
	 * Queues one sp command ("money 100000", "sp" prefix optional). Resolves with SkiPanel's result, or undefined
	 * when SkiPanel is offline or didn't answer in time.
	 */
	send(command: string): Promise<CommandResult | undefined> {
		const text = command.replace(/[\r\n\t]+/g, " ").trim();
		if (text === "" || !this.online) return Promise.resolve(undefined);
		// Ids are based on the clock so they keep growing across plugin restarts.
		const id = Math.max(Date.now(), this.lastId + 1);
		this.lastId = id;
		return new Promise((resolve) => {
			this.pending.push({ id, text, queuedAt: Date.now(), resolve });
			this.flush();
		});
	}

	poll(): void {
		let text: string;
		try {
			text = readFileSync(this.statePath, "utf8");
		} catch {
			text = ""; // missing (between SkiPanel's remove and rename, or never written)
		}
		if (text !== "" && text !== this.lastText) {
			try {
				this.state = JSON.parse(text) as GameState;
				this.lastText = text;
			} catch {
				// half-written or malformed: keep the last good state
			}
		}
		this.settle();
		this.flush();
		this.emit("state", this.online ? this.state : undefined);
	}

	/** Resolves commands SkiPanel has answered and drops them from the queue. */
	private settle(): void {
		const now = Date.now();
		const results = Array.isArray(this.state?.results) ? this.state.results : [];
		const ranUpTo = this.state?.lastId ?? 0;
		this.pending = this.pending.filter((p) => {
			if (p.id <= ranUpTo) {
				p.resolve(results.find((r) => r.id === p.id));
				return false;
			}
			if (now - p.queuedAt > this.timeoutMs) {
				p.resolve(undefined);
				return false;
			}
			return true;
		});
	}

	/** Rewrites commands.txt with the commands SkiPanel hasn't run yet (a temp file and a rename, retried). */
	private flush(): void {
		const body = this.pending.map((p) => `${p.id}\t${p.text}\n`).join("");
		if (body === this.written) return;
		try {
			writeFileSync(this.tmpPath, body, "utf8");
			renameSync(this.tmpPath, this.commandsPath);
			this.written = body;
		} catch {
			// SkiPanel is reading it right now; the next poll tries again.
		}
	}
}

/** Reads a dotted path such as "weather.heldF" from the state. */
export function lookup(state: GameState | undefined, dotted: string): unknown {
	let value: unknown = state;
	for (const part of dotted.split(".")) {
		if (value === null || typeof value !== "object") return undefined;
		value = (value as Record<string, unknown>)[part];
	}
	return value;
}

/**
 * Tests a watch expression against the state: "staff.tireless" (truthy), "weather.heldF=10" (within 0.5),
 * "staff.xpFactor>1", "staff.xpFactor<1". Missing values are false.
 */
export function watch(state: GameState | undefined, expression: string): boolean {
	const match = expression.trim().match(/^([\w.]+)\s*(?:([=<>])\s*(-?[\d.]+))?$/);
	if (!match) return false;
	const value = lookup(state, match[1]);
	if (value === undefined || value === null) return false;
	if (!match[2]) return value !== false && value !== 0 && value !== "";
	const n = Number(value);
	const target = Number(match[3]);
	if (Number.isNaN(n)) return false;
	if (match[2] === "=") return Math.abs(n - target) < 0.5;
	return match[2] === ">" ? n > target : n < target;
}
