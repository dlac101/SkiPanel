import { expect, test } from "bun:test";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { compact, shortTrail, title } from "./format.js";
import { type GameState, SkiPanelLink, watch } from "./link.js";

const base = (extra: Partial<GameState> = {}): GameState => ({
	v: 1, time: Math.floor(Date.now() / 1000), started: 0, lastId: 0, loaded: true, results: {}, ...extra,
});

test("watch expressions", () => {
	const s = base({ weather: { type: 2, name: "Snowing", tempC: -12, tempF: 10.4, nextChange: 2, heldF: 10.000001 }, staff: { tireless: true, noBreakdowns: false, xpFactor: 10 } });
	expect(watch(s, "weather.heldF=10")).toBe(true);
	expect(watch(s, "weather.heldF=35")).toBe(false);
	expect(watch(s, "staff.tireless")).toBe(true);
	expect(watch(s, "staff.noBreakdowns")).toBe(false);
	expect(watch(s, "staff.xpFactor>1")).toBe(true);
	expect(watch(s, "speed.heldRate")).toBe(false);
	expect(watch(undefined, "staff.tireless")).toBe(false);
});

test("titles", () => {
	expect(compact(1253400)).toBe("1.25M");
	expect(compact(40000)).toBe("40K");
	expect(compact(2000)).toBe("2,000");
	expect(title("money", base({ money: { balance: 1253400, loans: 2, loanTotal: 40000 } }))).toBe("$1.25M\n2 loans\n$40K");
	expect(title("money", undefined)).toBe("SkiPanel\noffline");
	expect(title("money", base({ money: { balance: 2000, loans: 0, loanTotal: 0, frozen: true } }))).toBe("$2,000\nfrozen");
	expect(title("snow", base({ snow: { count: 2, blowing: 1, free: true, boost: 10 } }))).toBe("1/2\nblowing\nfree x10");
	expect(title("snow", base({ snow: { count: 0, blowing: 0, free: false, boost: 1 } }))).toBe("No snow-\nblowers");
	expect(title("trails", base({ trails: { total: 31, open: 29, closed: 2, groomed: 5, daylight: true, limited: 5 } }))).toBe("29 open\n2 closed\n5 groomed\ndaylight");
	expect(watch(base({ trails: { total: 1, open: 1, closed: 0, groomed: 0, daylight: true } }), "trails.daylight")).toBe(true);
	expect(title("wind", base({ wind: { calm: false, cap: 10, mph: 25, slowed: 3 } }))).toBe("Wind\n25 mph\n3 lifts slowed");
	expect(title("wind", base({ wind: { calm: true, cap: 10, mph: 12, slowed: 0 } }))).toBe("Wind\n12 mph\ncalm ≤10");
	expect(watch(base({ wind: { calm: true, cap: 10, mph: 12, slowed: 0 } }), "wind.calm")).toBe(true);
	expect(watch(base({ snowreport: { on: true, demand: 0.85, month: 0.25 } }), "snowreport.on")).toBe(true);
	expect(watch(base({ snowreport: { on: false } }), "snowreport.on")).toBe(false);
	expect(watch(base({}), "snowreport.on")).toBe(false);
	expect(title("lights", base({ lights: {} }))).toBe("Lights\nselect\na trail");
	expect(title("blowers", base({ blowers: {} }))).toBe("Snow\nselect\na trail");
	expect(title("blowers", base({ blowers: { selected: "Home Free", covered: 62 } }))).toBe("Snow\nHome\nFree\n62%");
	expect(title("lights", base({ lights: { selected: "Easy Street", same: 2 } }))).toBe("Lights\nEasy\nStreet\n2 same\nname!");
	expect(title("blowers", base({ blowers: { selected: "Easy Street", same: 2 } }))).toBe("Snow\nEasy\nStreet\n2 same\nname!");
	expect(title("chairs", base({ lifts: { selected: "Nova Chair", interval: 5.3, own: 8, wait: 245 } }))).toBe("Chairs ▲\nNova\nChair\n5.3s*\nwait 4m");
	expect(title("chairs", base({ lifts: { selected: "Whirlwind Quad", interval: 8, own: 8, wait: 40 } }))).toBe("Chairs ▲\nWhirlwi…\nQuad\n8s\nwait 40s");
	expect(title("chairs", base({ lifts: { selected: "Uplift", interval: 4.5, own: 8, wait: 0 } }))).toBe("Chairs ▲\nUplift\n4.5s*\nno line");
	expect(title("chairs", base({ lifts: { selected: "Nova", same: 2 } }))).toBe("Chairs\nNova\n2 same\nname!");
	expect(title("chairs", base({ lifts: {} }))).toBe("Chairs ▲\nselect\na lift");
	expect(title("chairs", base({}))).toBe("Chairs ▲\n?");
	expect(title("demolish", base({}))).toBe("Demolish\n?");
	expect(title("demolish", base({ demolish: {} }))).toBe("Demolish\nselect\na trail");
	expect(title("demolish", base({ demolish: { selected: "Harebell Creek" } }))).toBe("Demolish\nHarebell\nCreek");
	expect(title("demolish", base({ demolish: { selected: "Harebell Creek", armed: 8, lights: 7, blowers: 2 } }))).toBe("AGAIN 8s\nHarebell\nCreek\n-7L 2B");
	expect(title("demolish", base({ demolish: { selected: "Upper Fang", armed: 0, lights: 0, blowers: 0 } }))).toBe("AGAIN 0s\nUpper\nFang\n-no gear");
	expect(title("demolish", base({ demolish: { selected: "Easy Street", same: 2 } }))).toBe("Demolish\nEasy\nStreet\n2 same\nname!");
	expect(shortTrail("Shorty's Escape")).toBe("Shorty's\nEscape");
	expect(shortTrail("Pika Romp")).toBe("Pika\nRomp");
	expect(shortTrail("Ice Ice Baby")).toBe("Ice Ice\nBaby");
	expect(shortTrail("Snowy")).toBe("Snowy");
	expect(shortTrail("Supercalifragilistic Run")).toBe("Superca…\nRun");
	expect(shortTrail("A B C D E F G H I J K")).toBe("A B C D\nE F G H…");
	expect(shortTrail("Falcon Highway Extension Two")).toBe("Falcon\nHighway…");
	const st = { tireless: false, noBreakdowns: false, xpFactor: 1 };
	expect(title("promote", base({ staff: { ...st, promotions: 2 } }))).toBe("Promote\n2 ready");
	expect(title("promote", base({ staff: { ...st, promotions: 0 } }))).toBe("Promote\nnobody\nready");
	expect(title("promote", base({ staff: st }))).toBe("Promote\n?");
	expect(title("lights", base({ lights: { selected: "Frosty Lane", lit: 100 } }))).toBe("Lights\nFrosty\nLane\n100%");
	expect(title("lights", base({ lights: { selected: "Old Joe's Wipeout", lit: 0 } }))).toBe("Lights\nOld\nJoe's…\n0%");
	expect(title("guests", base({ guests: { count: 87, happiness: 0.8, more: 2 } }))).toBe("87\nguests x2\n80% happy");
	const m = { ticket: 180, neutral: 120, max: 180, demand: 0.62, running: 0, left: 0, available: 2 };
	expect(title("tickets", base({ marketing: m }))).toBe("$180\ndemand\n62%");
	expect(title("campaigns", base({ marketing: m }))).toBe("No ads\n2 ready");
	expect(title("campaigns", base({ marketing: { ...m, running: 1, left: 3.46 } }))).toBe("1 ad on\n3.5h left");
	expect(title("weather", base({ weather: { type: 2, name: "Snowing", tempC: -8, tempF: 17.6, nextChange: 3.21, heldF: 17.6, auto: true } }))).toBe("Snowing\n18°F snow\nnext 3.2h");
	const sunny = { type: 0, name: "Sunny", tempC: 5, tempF: 41, nextChange: 2.5 };
	expect(title("temp", base({ weather: sunny }))).toBe("Temp\n41°F\nnot held");
	expect(title("temp", base({ weather: { ...sunny, tempF: 25, heldF: 25 } }))).toBe("Temp\n25°F\nheld");
	expect(title("temp", base({ weather: { ...sunny, tempF: 17.6, heldF: 17.6, auto: true } }))).toBe("Temp\n18°F\nsnow hold");
	expect(title("temp", base({}))).toBe("Temp\n?");
});

test("queues commands and settles them from state.json", async () => {
	const dir = mkdtempSync(path.join(tmpdir(), "skipanel-link-"));
	const link = new SkiPanelLink(dir, 3000);
	writeFileSync(path.join(dir, "state.json"), JSON.stringify(base()));
	link.start(50);

	const pending = link.send("sp money 100000");
	const queued = readFileSync(path.join(dir, "commands.txt"), "utf8");
	const match = queued.match(/^(\d+)\tsp money 100000\n$/);
	expect(match).not.toBeNull();
	const id = Number(match![1]);

	// SkiPanel runs it and reports back.
	writeFileSync(path.join(dir, "state.json"), JSON.stringify(base({ lastId: id, results: [{ id, cmd: "sp money 100000", ok: true, text: "Added $100,000." }] })));
	const result = await pending;
	expect(result?.ok).toBe(true);
	expect(result?.text).toBe("Added $100,000.");
	await Bun.sleep(100);
	expect(readFileSync(path.join(dir, "commands.txt"), "utf8")).toBe("");
	link.stop();
});

test("doesn't queue while SkiPanel is offline", async () => {
	const dir = mkdtempSync(path.join(tmpdir(), "skipanel-link-"));
	const link = new SkiPanelLink(dir);
	writeFileSync(path.join(dir, "state.json"), JSON.stringify(base({ time: 1000 })));
	link.start(50);
	expect(link.online).toBe(false);
	expect(await link.send("money")).toBeUndefined();
	link.stop();
});
