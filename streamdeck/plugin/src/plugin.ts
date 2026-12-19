// SkiPanel Stream Deck plugin: runs SkiPanel's sp commands and shows live values from Ski-E-O on the keys,
// through the file link in %LOCALAPPDATA%\SkiPanel\link (see link.ts). Works without the game focused.
import streamDeck from "@elgato/streamdeck";
import { CommandAction, DisplayAction, ToggleAction } from "./actions.js";
import { SkiPanelLink } from "./link.js";

streamDeck.logger.setLevel("info");

const link = new SkiPanelLink();
link.start();
streamDeck.logger.info(`SkiPanel link folder: ${link.dir}`);

let wasOnline: boolean | undefined;
link.on("state", (state) => {
	const online = state !== undefined;
	if (online !== wasOnline) streamDeck.logger.info(online ? "SkiPanel online" : "SkiPanel offline");
	wasOnline = online;
});

streamDeck.actions.registerAction(new CommandAction(link));
streamDeck.actions.registerAction(new DisplayAction(link));
streamDeck.actions.registerAction(new ToggleAction(link));

await streamDeck.connect();
