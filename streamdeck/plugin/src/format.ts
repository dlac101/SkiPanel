// Turns SkiPanel's live state into short key titles (about 10 characters a line, 3 lines at 12 px).
import type { GameState } from "./link.js";

export const DISPLAYS = ["money", "level", "weather", "wind", "lights", "blowers", "trails", "snow", "guests", "tickets", "campaigns", "speed", "staff", "promote"] as const;
export type Display = (typeof DISPLAYS)[number];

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
		case "wind": {
			const w = state.wind;
			if (!w) return "Wind\n?";
			const slowed = w.slowed > 0 ? `${w.slowed} lift${w.slowed > 1 ? "s" : ""} slowed` : "lifts OK";
			return `Wind\n${w.mph} mph\n${w.calm ? `calm ≤${w.cap}` : slowed}`;
		}
		case "lights": {
			const l = state.lights;
			if (!l || !l.selected) return "Lights\nselect\na trail";
			const name = l.selected.length > 12 ? `${l.selected.slice(0, 11)}…` : l.selected;
			return `Lights\n${name}\n${l.lit !== undefined ? `${l.lit}% lit` : "?"}`;
		}
		case "blowers": {
			const l = state.blowers;
			if (!l || !l.selected) return "Snow\nselect\na trail";
			const name = l.selected.length > 12 ? `${l.selected.slice(0, 11)}…` : l.selected;
			return `Snow\n${name}\n${l.covered !== undefined ? `${l.covered}% covered` : "?"}`;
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
	}
}
