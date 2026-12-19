// The plugin's three key types. Each reads the shared SkiPanel link.
import streamDeck, {
	type KeyAction,
	type KeyDownEvent,
	SingletonAction,
	type WillAppearEvent,
	type WillDisappearEvent,
	type DidReceiveSettingsEvent,
} from "@elgato/streamdeck";
import { type Display, DISPLAYS, title } from "./format.js";
import { type GameState, type SkiPanelLink, watch } from "./link.js";

const UUID = "com.dlac101.skipanel";

type Flashable = { showOk(): Promise<void>; showAlert(): Promise<void> };

/** Sends a command and flashes the key: a tick when SkiPanel ran it, a warning triangle otherwise. */
async function run(link: SkiPanelLink, action: Flashable, command: string | undefined): Promise<void> {
	if (!command?.trim()) return;
	const result = await link.send(command);
	if (result === undefined) {
		streamDeck.logger.warn(`"${command}": no answer (SkiPanel ${link.online ? "busy" : "offline"})`);
		await action.showAlert();
	} else {
		streamDeck.logger.info(`"${command}" -> ${result.ok === false ? "failed" : "ok"}: ${result.text}`);
		await (result.ok === false ? action.showAlert() : action.showOk());
	}
}

// Command ----------------------------------------------------------------------------------------

type CommandSettings = { command?: string };

/** Runs one sp command, e.g. "money 100000". The title is the user's own. */
export class CommandAction extends SingletonAction<CommandSettings> {
	override readonly manifestId = `${UUID}.command`;

	constructor(private readonly link: SkiPanelLink) {
		super();
	}

	override async onKeyDown(ev: KeyDownEvent<CommandSettings>): Promise<void> {
		await run(this.link, ev.action, ev.payload.settings.command);
	}
}

// Live value ---------------------------------------------------------------------------------------

type DisplaySettings = { show?: Display; command?: string };

/** Shows a live value from the game as its title; optionally runs a command when pressed. */
export class DisplayAction extends SingletonAction<DisplaySettings> {
	override readonly manifestId = `${UUID}.display`;
	private readonly shown = new Map<string, string>();
	private readonly settings = new Map<string, DisplaySettings>();

	constructor(private readonly link: SkiPanelLink) {
		super();
		link.on("state", (state) => void this.refresh(state));
	}

	private async refresh(state: GameState | undefined): Promise<void> {
		for (const action of this.actions) {
			const settings = this.settings.get(action.id);
			if (action.isKey() && settings) await this.show(action, settings, state);
		}
	}

	private async show(action: KeyAction<DisplaySettings>, settings: DisplaySettings, state: GameState | undefined): Promise<void> {
		const show = DISPLAYS.includes(settings.show as Display) ? (settings.show as Display) : "money";
		const text = title(show, state);
		if (this.shown.get(action.id) === text) return;
		this.shown.set(action.id, text);
		await action.setTitle(text);
	}

	override async onWillAppear(ev: WillAppearEvent<DisplaySettings>): Promise<void> {
		if (!ev.action.isKey()) return;
		this.shown.delete(ev.action.id);
		this.settings.set(ev.action.id, ev.payload.settings);
		await this.show(ev.action, ev.payload.settings, this.link.online ? this.link.state : undefined);
	}

	override async onDidReceiveSettings(ev: DidReceiveSettingsEvent<DisplaySettings>): Promise<void> {
		if (!ev.action.isKey()) return;
		this.shown.delete(ev.action.id);
		this.settings.set(ev.action.id, ev.payload.settings);
		await this.show(ev.action, ev.payload.settings, this.link.online ? this.link.state : undefined);
	}

	override onWillDisappear(ev: WillDisappearEvent<DisplaySettings>): void {
		this.shown.delete(ev.action.id);
		this.settings.delete(ev.action.id);
	}

	override async onKeyDown(ev: KeyDownEvent<DisplaySettings>): Promise<void> {
		await run(this.link, ev.action, ev.payload.settings.command);
	}
}

// Toggle -------------------------------------------------------------------------------------------------

type ToggleSettings = { watch?: string; on?: string; off?: string };

/**
 * Two-state key that follows the game: state 1 ("on") while the watch expression is true, e.g. "weather.heldF=10".
 * Pressing runs `off` when on (if set) and `on` otherwise. The state only changes from the game, never on press.
 */
export class ToggleAction extends SingletonAction<ToggleSettings> {
	override readonly manifestId = `${UUID}.toggle`;
	private readonly shown = new Map<string, number>();
	private readonly settings = new Map<string, ToggleSettings>();

	constructor(private readonly link: SkiPanelLink) {
		super();
		link.on("state", (state) => void this.refresh(state));
	}

	private isOn(settings: ToggleSettings, state: GameState | undefined): boolean {
		return state !== undefined && state.loaded && !!settings.watch && watch(state, settings.watch);
	}

	private async refresh(state: GameState | undefined): Promise<void> {
		for (const action of this.actions) {
			const settings = this.settings.get(action.id);
			if (action.isKey() && settings) await this.show(action, settings, state);
		}
	}

	private async show(action: KeyAction<ToggleSettings>, settings: ToggleSettings, state: GameState | undefined): Promise<void> {
		const value = this.isOn(settings, state) ? 1 : 0;
		if (this.shown.get(action.id) === value) return;
		this.shown.set(action.id, value);
		await action.setState(value);
	}

	override async onWillAppear(ev: WillAppearEvent<ToggleSettings>): Promise<void> {
		if (!ev.action.isKey()) return;
		this.shown.delete(ev.action.id);
		this.settings.set(ev.action.id, ev.payload.settings);
		await this.show(ev.action, ev.payload.settings, this.link.online ? this.link.state : undefined);
	}

	override async onDidReceiveSettings(ev: DidReceiveSettingsEvent<ToggleSettings>): Promise<void> {
		if (!ev.action.isKey()) return;
		this.shown.delete(ev.action.id);
		this.settings.set(ev.action.id, ev.payload.settings);
		await this.show(ev.action, ev.payload.settings, this.link.online ? this.link.state : undefined);
	}

	override onWillDisappear(ev: WillDisappearEvent<ToggleSettings>): void {
		this.shown.delete(ev.action.id);
		this.settings.delete(ev.action.id);
	}

	override async onKeyDown(ev: KeyDownEvent<ToggleSettings>): Promise<void> {
		const { settings } = ev.payload;
		const on = this.isOn(settings, this.link.online ? this.link.state : undefined);
		const command = on && settings.off?.trim() ? settings.off : settings.on;
		await run(this.link, ev.action, command);
		// Show the game's state again at once (Stream Deck may have flipped it on press).
		this.shown.delete(ev.action.id);
		if (ev.action.isKey()) await this.show(ev.action, settings, this.link.online ? this.link.state : undefined);
	}
}
