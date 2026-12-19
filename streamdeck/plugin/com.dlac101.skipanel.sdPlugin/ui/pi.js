// Minimal property inspector for the SkiPanel actions (no external libraries).
// Every element with data-setting="name" edits that key of the action's settings.
let socket;
let context;
let settings = {};

function fill() {
	for (const el of document.querySelectorAll("[data-setting]")) {
		const value = settings[el.dataset.setting];
		el.value = value ?? el.dataset.default ?? "";
	}
	document.dispatchEvent(new CustomEvent("settings", { detail: settings }));
}

function save() {
	for (const el of document.querySelectorAll("[data-setting]")) {
		settings[el.dataset.setting] = el.value;
	}
	if (socket?.readyState === WebSocket.OPEN) {
		socket.send(JSON.stringify({ event: "setSettings", context, payload: settings }));
	}
}

let timer;
document.addEventListener("input", () => {
	clearTimeout(timer);
	timer = setTimeout(save, 400);
});
document.addEventListener("change", save);

window.skipanelSave = save;

window.connectElgatoStreamDeckSocket = (port, uuid, event, info, actionInfo) => {
	context = uuid;
	settings = JSON.parse(actionInfo).payload?.settings ?? {};
	socket = new WebSocket(`ws://127.0.0.1:${port}`);
	socket.onopen = () => socket.send(JSON.stringify({ event, uuid }));
	socket.onmessage = (message) => {
		const data = JSON.parse(message.data);
		if (data.event === "didReceiveSettings") {
			settings = data.payload?.settings ?? {};
			fill();
		}
	};
	fill();
};
