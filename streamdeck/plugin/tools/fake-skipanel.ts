// Stands in for SkiPanel when the game isn't running: writes state.json once a second and "runs" the commands the
// plugin queues (money, temp, speed and staff change the fake state; everything else just answers ok).
// bun tools/fake-skipanel.ts [seconds=60]
import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";

const dir = process.env.SKIPANEL_LINK_DIR ?? path.join(process.env.LOCALAPPDATA ?? ".", "SkiPanel", "link");
const seconds = Number(process.argv[2] ?? 60);
mkdirSync(dir, { recursive: true });
const commandsPath = path.join(dir, "commands.txt");

let lastId = 0;
for (const line of existsSync(commandsPath) ? readFileSync(commandsPath, "utf8").split("\n") : []) {
	lastId = Math.max(lastId, Number(line.split("\t")[0]) || 0);
}
const results: { id: number; cmd: string; ok: boolean; text: string }[] = [];
const game = {
	money: { balance: 1253400, loans: 2, loanTotal: 40000 },
	progress: { level: 3, name: "Local Favourite", xp: 1200, next: 2000, max: false },
	weather: { type: 0, name: "Sunny", tempC: 5, tempF: 41, nextChange: 2.5 } as Record<string, unknown>,
	trails: { total: 9, open: 7, closed: 2, groomed: 4 },
	staff: { tireless: false, noBreakdowns: false, xpFactor: 1 },
	speed: { paused: false } as Record<string, unknown>,
	guests: { count: 70, happiness: 0.77 },
};

function run(command: string): [boolean, string] {
	const [name, ...args] = command.replace(/^sp\s+/, "").split(/\s+/);
	switch (name) {
		case "money":
			game.money.balance += Number(args[0] ?? 100000);
			return [true, `Added $${args[0] ?? 100000}`];
		case "temp":
			if (args[0] === "off") delete game.weather.heldF;
			else if (args[0] === "up" || args[0] === "down") {
				const f = Number(game.weather.heldF ?? game.weather.tempF);
				const next = args[0] === "up" ? (Math.floor(f / 5 + 1e-6) + 1) * 5 : (Math.ceil(f / 5 - 1e-6) - 1) * 5;
				game.weather.heldF = game.weather.tempF = Math.max(-20, Math.min(60, next));
			} else game.weather.heldF = game.weather.tempF = parseFloat(args[0]);
			return [true, `temp ${args.join(" ")}`];
		case "speed":
			if (args[0] === "off") delete game.speed.heldRate;
			else game.speed.heldRate = Number(args[0]);
			return [true, `speed ${args.join(" ")}`];
		case "staff":
			if (args[0] === "tireless") game.staff.tireless = args[1] !== "off";
			if (args[0] === "nobreakdowns") game.staff.noBreakdowns = args[1] !== "off";
			if (args[0] === "xp") game.staff.xpFactor = Number(args[1]);
			return [true, `staff ${args.join(" ")}`];
		case "fail":
			return [false, "fail failed: on purpose"];
		default:
			return [true, `(fake) ${command}`];
	}
}

const started = Math.floor(Date.now() / 1000);
const timer = setInterval(() => {
	let text = "";
	try {
		text = readFileSync(commandsPath, "utf8");
	} catch {}
	for (const line of text.split("\n")) {
		const [idText, command] = line.split("\t");
		const id = Number(idText);
		if (!id || id <= lastId || !command) continue;
		lastId = id;
		const [ok, reply] = run(command);
		console.log(`${id} ${command} -> ${reply}`);
		results.push({ id, cmd: command, ok, text: reply });
		if (results.length > 10) results.shift();
	}
	const state = { v: 1, time: Math.floor(Date.now() / 1000), started, lastId, results, loaded: true, ...game };
	writeFileSync(path.join(dir, "state.tmp"), JSON.stringify(state));
	rmSync(path.join(dir, "state.json"), { force: true });
	renameSync(path.join(dir, "state.tmp"), path.join(dir, "state.json"));
}, 250);

setTimeout(() => {
	clearInterval(timer);
	console.log("fake SkiPanel stopped");
}, seconds * 1000);
console.log(`fake SkiPanel writing ${dir} for ${seconds} s`);
