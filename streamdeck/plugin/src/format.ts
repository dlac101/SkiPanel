// Turns SkiPanel's live state into short key titles (about 8 characters a line at 12 px, so nothing runs off the
// key; up to 4 lines).
import type { GameState } from "./link.js";

export const DISPLAYS = ["money", "level", "weather", "temp", "wind", "lights", "blowers", "trails", "snow", "guests", "tickets", "campaigns", "speed", "staff", "promote", "chairs", "demolish"] as const;
export type Display = (typeof DISPLAYS)[number];

/**
 * A trail name in at most `maxLines` lines of `width` characters, for the trail keys: words packed in order, a word
 * too long for a line cut with "…", and the last line ends with "…" when words are left over.
 * "Shorty's Escape" -> "Shorty's\nEscape", "Old Joe's Wipeout" -> "Old\nJoe's…".
 */
export function shortTrail(name: string, width = 8, maxLines = 2): string {
	const words = name.split(/\s+/).filter(Boolean);
	const lines: string[] = [];
	let i = 0;
	while (i < words.length && lines.length < maxLines) {
		let line = words[i].length > width ? `${words[i].slice(0, width - 1)}…` : words[i];
		i++;
		while (i < words.length && line.length + 1 + words[i].length <= width) {
			line += ` ${words[i]}`;
			i++;
		}
		lines.push(line);
	}
	if (i < words.length && lines.length > 0) {
		const last = lines[lines.length - 1];
		lines[lines.length - 1] = last.endsWith("…") ? last : last.length < width ? `${last}…` : `${last.slice(0, width - 1)}…`;
	}
	return lines.join("\n");
}

/** 1234 -> "1.2K", 1250000 -> "1.25M". */
export function compact(n: number): string {
	const abs = Math.abs(n);
	const sign = n < 0 ? "-" : "";
	const fmt = (v: number, unit: string) => {
		const digits = v >= 100 ? 0 : v >= 10 ? 1 : 2;
		return sign + Number(v.toFixed(digits)).toString() + unit;
	};
	if (abs >= 1e9) return fmt(abs / 1e9, "B");
	if (abs >= 1e6) return fmt(abs / 1e6, "M");
	if (abs >= 1e4) return fmt(abs / 1e3, "K");
	return sign + Math.round(abs).toLocaleString("en-US");
}

export const money = (n: number) => (n < 0 ? "-$" : "$") + compact(Math.abs(n));

export function title(display: Display, state: GameState | undefined): string {
	if (state === undefined) return "SkiPanel\noffline";
	if (!state.loaded) return "No resort\nloaded";
	switch (display) {
		case "money": {
			const m = state.money;
			if (!m) return "Money\n?";
			const loans = m.loans > 0 ? `${m.loans} loan${m.loans > 1 ? "s" : ""}\n${money(m.loanTotal)}` : "No loans";
			return `${money(m.balance)}\n${m.frozen ? "frozen" : loans}`;
		}
		case "level": {
			const p = state.progress;
			if (!p) return "Level\n?";
			return p.max ? `Level ${p.level}\nmax\n${compact(p.xp)} XP` : `Level ${p.level}\n${compact(p.xp)}\n/ ${compact(p.next)} XP`;
		}
		case "weather": {
			const w = state.weather;
			if (!w) return "Weather\n?";
			const held = w.heldF !== undefined ? (w.auto ? " snow" : " held") : "";
			return `${w.name}\n${Math.round(w.tempF)}°F${held}\nnext ${w.nextChange.toFixed(1)}h`;
		}
		case "temp": {
			// Sits between the Temp ▼ and Temp ▲ keys; its own press gives the temperature back to the game.
			const w = state.weather;
			if (!w) return "Temp\n?";
			const held = w.heldF === undefined ? "not held" : w.auto ? "snow hold" : "held";
			return `Temp\n${Math.round(w.tempF)}°F\n${held}`;
		}
		case "wind": {
			const w = state.wind;
			if (!w) return "Wind\n?";
			const slowed = w.slowed > 0 ? `${w.slowed} lift${w.slowed > 1 ? "s" : ""} slowed` : "lifts OK";
			return `Wind\n${w.mph} mph\n${w.calm ? `calm ≤${w.cap}` : slowed}`;
		}
		case "lights": {
			const l = state.lights;
			if (!l || !l.selected) return "Lights\nselect\na trail";
			const name = shortTrail(l.selected);
			if (l.same) return `Lights\n${name}\n${l.same} same\nname!`;
			return `Lights\n${name}\n${l.lit !== undefined ? `${l.lit}%` : "?"}`;
		}
		case "blowers": {
			const l = state.blowers;
			if (!l || !l.selected) return "Snow\nselect\na trail";
			const name = shortTrail(l.selected);
			if (l.same) return `Snow\n${name}\n${l.same} same\nname!`;
			return `Snow\n${name}\n${l.covered !== undefined ? `${l.covered}%` : "?"}`;
		}
		case "trails": {
			const t = state.trails;
			if (!t) return "Trails\n?";
			return `${t.open} open\n${t.closed} closed\n${t.groomed} groomed${t.daylight ? "\ndaylight" : ""}`;
		}
		case "snow": {
			const s = state.snow;
			if (!s) return "Snow\n?";
			if (s.count === 0) return "No snow-\nblowers";
			const extras = [s.free && "free", s.boost !== 1 && `x${s.boost}`].filter(Boolean).join(" ");
			return `${s.blowing}/${s.count}\nblowing${extras ? `\n${extras}` : ""}`;
		}
		case "guests": {
			const g = state.guests;
			if (!g) return "Guests\n?";
			const happy = g.happiness !== undefined ? `\n${Math.round(g.happiness * 100)}% happy` : "";
			return `${g.count}\n${g.more !== undefined ? `guests x${g.more}` : "guests"}${happy}`;
		}
		case "tickets": {
			const m = state.marketing;
			if (!m) return "Tickets\n?";
			return `${money(m.ticket)}\ndemand\n${Math.round(m.demand * 100)}%`;
		}
		case "campaigns": {
			const m = state.marketing;
			if (!m) return "Ads\n?";
			if (m.running > 0) return `${m.running} ad${m.running > 1 ? "s" : ""} on\n${m.left.toFixed(1)}h left`;
			return `No ads\n${m.available} ready`;
		}
		case "speed": {
			const s = state.speed;
			if (!s) return "Speed\n?";
			return `${s.paused ? "Paused" : "Running"}\n${s.heldRate !== undefined ? `${s.heldRate}x held` : "normal"}`;
		}
		case "staff": {
			const s = state.staff;
			if (!s) return "Staff\n?";
			const on = [
				s.tireless && "tireless",
				s.noBreakdowns && "no break",
				s.xpFactor > 1 && `XP x${Math.round(s.xpFactor)}`,
				(s.restFactor ?? 1) > 1 && `rest x${s.restFactor}`,
				(s.perBuilding ?? 1) > 1 && `${s.perBuilding}x/bldg`,
			].filter(Boolean);
			return on.length ? `Staff\n${on.join("\n")}` : "Staff\nnormal";
		}
		case "promote": {
			const n = state.staff?.promotions;
			if (n === undefined) return "Promote\n?";
			return n > 0 ? `Promote\n${n} ready` : "Promote\nnobody\nready";
		}
		case "chairs": {
			const l = state.lifts;
			// The lift open in the game's building panel: its name, seconds per chair (* = SkiPanel's), its wait.
			if (!l) return "Chairs ▲\n?";
			if (!l.selected) return "Chairs ▲\nselect\na lift";
			const name = shortTrail(l.selected);
			if (l.same) return `Chairs\n${name}\n${l.same} same\nname!`;
			const secs = (n?: number) => (n === undefined ? "?" : `${Number(n.toFixed(1))}s`);
			const changed = l.interval !== undefined && l.own !== undefined && l.interval < l.own - 0.01;
			const wait = !l.wait ? "no line" : l.wait >= 60 ? `wait ${Math.round(l.wait / 60)}m` : `wait ${l.wait}s`;
			return `Chairs ▲\n${name}\n${secs(l.interval)}${changed ? "*" : ""}\n${wait}`;
		}
		case "demolish": {
			// Press once to arm (SkiPanel looks); press again while armed to demolish the trail and its own gear.
			const d = state.demolish;
			if (!d) return "Demolish\n?";
			if (!d.selected) return "Demolish\nselect\na trail";
			const name = shortTrail(d.selected);
			if (d.same) return `Demolish\n${name}\n${d.same} same\nname!`;
			if (d.armed === undefined) return `Demolish\n${name}`;
			const gear = [d.lights && `${d.lights}L`, d.blowers && `${d.blowers}B`].filter(Boolean).join(" ") || "no gear";
			return `AGAIN ${d.armed}s\n${name}\n-${gear}`;
		}
	}
}
