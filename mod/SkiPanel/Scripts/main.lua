-- SkiPanel entry point. A failure here must never break the game or other mods:
-- every startup step runs in its own pcall.
local function log(message) print("[SkiPanel] " .. tostring(message) .. "\n") end

local okCfg, cfg = pcall(require, "skipanel.config")
if not okCfg then
    log("Config failed to load, using defaults: " .. tostring(cfg))
    cfg = {}
end

-- Folder of this mod (…/Mods/SkiPanel), from this script's own path.
local source = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("\\", "/")
local MOD_DIR = source:match("^(.*)/Scripts/[^/]+$")

-- Registers a key bind from a { key = "INS", modifiers = { "CONTROL" } } spec. Returns its label.
local function bindKey(spec, callback)
    local key = Key[spec.key or ""]
    if key == nil then error("unknown key " .. tostring(spec.key)) end
    local mods, label = {}, {}
    for _, name in ipairs(spec.modifiers or {}) do
        local mod = ModifierKey[name]
        if mod == nil then error("unknown modifier " .. tostring(name)) end
        mods[#mods + 1] = mod
        label[#label + 1] = name
    end
    label[#label + 1] = spec.key
    if #mods > 0 then RegisterKeyBind(key, mods, callback) else RegisterKeyBind(key, callback) end
    return table.concat(label, "+")
end

-- Commands (shared by hotkeys and the console: "sp help").
local okCmd, errCmd = pcall(function()
    -- What SkiPanel changed before a reload (skipanel/saved.lua). Opened before the features load, since each
    -- feature takes its remembered values when it is first required.
    local okSaved, reloaded = pcall(function()
        if MOD_DIR == nil then error("could not work out the mod folder from " .. source) end
        return require("skipanel.saved").open(MOD_DIR)
    end)
    if not okSaved then log("Remembered settings unavailable: " .. tostring(reloaded)) end

    local commands = require("skipanel.commands")
    local money = require("skipanel.features.money")
    local progress = require("skipanel.features.progress")
    local weather = require("skipanel.features.weather")
    local trails = require("skipanel.features.trails")
    local staff = require("skipanel.features.staff")
    local time = require("skipanel.features.time")
    local guests = require("skipanel.features.guests")
    local snow = require("skipanel.features.snow")
    local marketing = require("skipanel.features.marketing")
    local lights = require("skipanel.features.lights")
    local wind = require("skipanel.features.wind")
    local snowmaking = require("skipanel.features.snowmaking")
    local usage = require("skipanel.features.usage")
    local lifts = require("skipanel.features.lifts")
local demolish = require("skipanel.features.demolish")
    local snowreport = require("skipanel.features.snowreport")

    local function onOff(word, default)
        if word == nil then return default end
        word = word:lower()
        if word == "on" or word == "1" or word == "true" then return true end
        if word == "off" or word == "0" or word == "false" then return false end
        error("expected on or off, got '" .. word .. "'")
    end

    commands.add("status", "everything at a glance", function()
        local lines = {}
        for _, f in ipairs({ money.status, progress.status, weather.status, wind.status, trails.status, snow.status, time.status,
            guests.status, marketing.ticketStatus }) do
            local ok, msg = pcall(f)
            lines[#lines + 1] = ok and msg or ("? " .. tostring(msg))
        end
        return table.concat(lines, "\n")
    end)

    -- Money
    commands.add("money", "sp money [amount] | set <amount> | freeze [on|off]", function(args)
        local action = (args[1] or ""):lower()
        if action == "set" then return money.setMoney(args[2]) end
        if action == "freeze" then return money.freeze(onOff(args[2], true)) end
        return money.addMoney(tonumber(args[1]) or cfg.add_money_amount or 100000)
    end)
    commands.add("payloans", "pay off every loan (SkiPanel covers the cost)", function(_, reply)
        return money.payOffLoans(reply)
    end)

    -- Reputation
    commands.add("xp", "add reputation XP: sp xp <amount>", function(args) return progress.addXP(args[1]) end)
    commands.add("levelup", "jump to the next reputation level", function(_, reply) return progress.levelUp(reply) end)
    commands.add("almostlevel", "stop 1 XP short of the next level", function(_, reply) return progress.almostLevel(reply) end)

    -- Weather
    commands.add("weather", "sp weather <sunny|cloudy|snow|blizzard> [hours=6]", function(args)
        if args[1] == nil then return weather.status() end
        local kind = weather.TYPES[args[1]:lower()]
        if kind == nil then error("weather must be sunny, cloudy, snow or blizzard") end
        return weather.setWeather(kind, tonumber(args[2]) or 6)
    end)
    commands.add("blizzard", "start a blizzard now: sp blizzard [hours=6]", function(args)
        return weather.setWeather(weather.TYPES.blizzard, tonumber(args[1]) or 6)
    end)
    commands.add("temp", "sp temp <value>[F|C] [hold] | sp temp up|down [step F=5] (held) | sp temp off", function(args)
        if args[1] == nil then return weather.status() end
        local word = args[1]:lower()
        if word == "off" then return weather.releaseTemperature() end
        if word == "up" or word == "down" then return weather.stepTemperature(word == "up" and 1 or -1, args[2]) end
        local number, unit = args[1]:match("^(-?[%d%.]+)%s*([CcFf]?)$")
        number = tonumber(number)
        if number == nil then error("temperature like 20F or -5C") end
        local celsius = (unit == "C" or unit == "c") and number or (number - 32) * 5 / 9
        return weather.setTemperature(celsius, (args[2] or ""):lower() == "hold")
    end)

    -- Trails
    commands.add("wind", "sp wind | calm [on|off] | cap <mph>", function(args)
        local action = (args[1] or ""):lower()
        if action == "calm" then return wind.setCalm(onOff(args[2], true)) end
        if action == "cap" then return wind.setCap(args[2]) end
        if action ~= "" then error("expected: sp wind | calm [on|off] | cap <mph>") end
        return wind.status()
    end)

    commands.add("trails", "sp trails <open|close|groom|ungroom> | daylight [on|off] | opening <time, e.g. 8:30 or 9am>", function(args)
        local action = (args[1] or ""):lower()
        if action == "daylight" then return trails.setDaylight(onOff(args[2], true)) end
        if action == "opening" then
            local text = table.concat(args, "", 2)
            local hour = trails.parseHour(text)
            if hour == nil then error("expected an opening time like 8:30 or 9am, got '" .. text .. "'", 0) end
            return trails.setAllOpenHour(hour)
        end
        if action == "open" then return trails.setAllOpen(true) end
        if action == "close" then return trails.setAllOpen(false) end
        if action == "groom" then return trails.setAllGroomed(true) end
        if action == "ungroom" then return trails.setAllGroomed(false) end
        return trails.status()
    end)

    commands.add("blowers", "sp blowers [trail] | plan <trail> | place <trail> (trail = name, id or selected; free snowblowers aimed into the trail, trees in front cleared; plan and place answer in two parts, the game keeps running meanwhile)", function(args, reply)
        local action = (args[1] or ""):lower()
        local query = table.concat(args, " ", 2)
        if action == "plan" then return snowmaking.planStatus(query, reply) end
        if action == "place" then return snowmaking.place(query, reply) end
        return snowmaking.status(args[1] and table.concat(args, " ") or nil)
    end)

    commands.add("lights", "sp lights [trail] | plan <trail> | place <trail> | clear <trail> (trail = name, id or selected; free Tower Lights, trees cleared; plan and place answer in two parts, the game keeps running meanwhile)", function(args, reply)
        local action = (args[1] or ""):lower()
        if action == "plan" or action == "place" or action == "clear" then
            local query = table.concat(args, " ", 2)
            if action == "plan" then return lights.planStatus(query, reply) end
            if action == "clear" then return lights.clear(query) end
            return lights.place(query, reply)
        end
        return lights.status(args[1] and table.concat(args, " ") or nil)
    end)

    commands.add("lifts", "sp lifts [faster|slower [lift|selected|all] | fast <lift|selected|all> [seconds] | normal <lift|selected|all>] (more chairs on a chairlift's cable)", function(args)
        local action = (args[1] or ""):lower()
        if action == "fast" then
            local secs = tonumber(args[#args]) and #args > 2 and args[#args] or nil
            local last = secs and #args - 1 or #args
            return lifts.fast(table.concat(args, " ", 2, last), secs)
        end
        if action == "normal" then return lifts.normal(table.concat(args, " ", 2)) end
        if action == "faster" then return lifts.faster(args[2] and table.concat(args, " ", 2) or nil) end
        if action == "slower" then return lifts.slower(args[2] and table.concat(args, " ", 2) or nil) end
        return lifts.status()
    end)

    commands.add("demolish", "sp demolish <trail> [confirm] | press (trail = full name, id or selected; also removes the Tower Lights and snowblowers that serve only it; look first, then confirm; press = the Stream Deck key: twice within 10 s on the selected trail)", function(args)
        local words = {}
        for i, a in ipairs(args) do words[i] = a end
        local confirm = #words > 1 and words[#words]:lower() == "confirm"
        if confirm then table.remove(words) end
        if #words == 1 and words[1]:lower() == "press" then return demolish.press() end
        return demolish.run(table.concat(words, " "), confirm)
    end)

    commands.add("usage", "sp usage [on|off|now] (trail and lift usage log, one line per quarter game hour)", function(args)
        local action = (args[1] or ""):lower()
        if action == "now" then return usage.now() end
        if action ~= "" then return usage.setOn(onOff(action)) end
        return usage.status()
    end)

    -- Snowmaking (free and boost are session-only)
    commands.add("snow", "sp snow [start|stop] | free [on|off] | boost <factor>|off", function(args)
        local action = (args[1] or ""):lower()
        if action == "start" then return snow.setBlowing(true) end
        if action == "stop" then return snow.setBlowing(false) end
        if action == "free" then return snow.setFree(onOff(args[2], true)) end
        if action == "boost" then return snow.setBoost(args[2] and args[2]:lower() or 10) end
        return snow.status()
    end)

    -- Staff (session-only settings)
    commands.add("staff", "sp staff <tireless|nobreakdowns> [on|off] | xp|wages|rest|perbuilding <factor>|off | promote (everyone ready)", function(args)
        local action = (args[1] or ""):lower()
        local factor = args[2] and args[2]:lower() or nil
        if action == "tireless" then return staff.tireless(onOff(args[2], true)) end
        if action == "nobreakdowns" then return staff.noBreakdowns(onOff(args[2], true)) end
        if action == "xp" then return staff.fastPromotions(factor == "off" and 1 or factor) end
        if action == "wages" then return staff.wageMultiplier(factor == "off" and 1 or factor) end
        if action == "rest" then return staff.fastRest(factor or 10) end
        if action == "perbuilding" then return staff.perBuilding(factor or 2) end
        if action == "promote" then return staff.promoteAll() end
        return staff.status()
    end)

    -- Time
    commands.add("speed", "sp speed <rate> [hold] | sp speed off", function(args)
        if args[1] == nil then return time.status() end
        if args[1]:lower() == "off" then return time.release() end
        return time.setSpeed(args[1], (args[2] or ""):lower() == "hold")
    end)

    -- Guests
    commands.add("snowreport", "sp snowreport [on|off]: guest demand from conditions (lifts open, fresh snow, weather), not the month", function(args)
        if args[1] == nil then return snowreport.status() end
        return snowreport.set(onOff(args[1]))
    end)

    commands.add("guests", "sp guests | cheer [happiness] [budget] | rich [factor=3] | more [factor=2]|off", function(args)
        local action = (args[1] or ""):lower()
        if action == "cheer" then return guests.cheerUp(args[2], args[3]) end
        if action == "rich" then return guests.rich(args[2]) end
        if action == "more" then return guests.more(args[2] and args[2]:lower() or nil) end
        return guests.status()
    end)

    commands.add("powderday", "force a powder-day rush: sp powderday [strength 0-1] | off", function(args)
        return guests.powderDay(args[1] and args[1]:lower() or nil)
    end)

    -- Marketing and tickets
    commands.add("campaign", "sp campaign [list] | <number|name> (free) | party (Apres Party, any season) | powder (Powder Chasers, any season) | extend [hours=24]", function(args)
        local action = (args[1] or ""):lower()
        if action == "" or action == "list" then return marketing.listCampaigns() end
        if action == "extend" then return marketing.extend(args[2]) end
        return marketing.launch(args[1])
    end)
    commands.add("tickets", "sp tickets [price|max|neutral] [day|half|night]", function(args, reply)
        if args[1] == nil then return marketing.ticketStatus() end
        return marketing.setTicketPrice(args[1]:lower(), args[2], reply)
    end)

    commands.installConsole(log)

    -- Hotkeys (keyboard and Stream Deck) run on the game thread, like the console.
    local bound = 0
    for _, spec in ipairs(cfg.hotkeys or {}) do
        local okBind, errBind = pcall(function()
            local label = bindKey(spec, function()
                ExecuteInGameThread(function() commands.run(spec.cmd, spec.args) end)
            end)
            bound = bound + 1
            if cfg.debug then log("Hotkey " .. label .. " -> sp " .. spec.cmd .. " " .. table.concat(spec.args or {}, " ")) end
        end)
        if not okBind then log("Hotkey for sp " .. tostring(spec.cmd) .. " skipped: " .. tostring(errBind)) end
    end
    log("Loaded. " .. bound .. " hotkeys. Console: sp help")

    -- Live values by group, read by the Stream Deck link and the in-game panel.
    local states = {
        money = money.state,
        progress = progress.state,
        weather = weather.state,
        wind = wind.state,
        lights = lights.state,
        blowers = snowmaking.state,
        lifts = lifts.state,
        trails = trails.state,
        snow = snow.state,
        marketing = marketing.state,
        staff = staff.state,
        speed = time.state,
        guests = guests.state,
        demolish = demolish.state,
        snowreport = snowreport.state,
    }

    -- Stream Deck plugin link: live values out, queued sp commands in (see skipanel/link.lua).
    if cfg.stream_deck_link ~= false then
        local okLink, errLink = pcall(function()
            require("skipanel.link").start(states, {
                dir = cfg.stream_deck_link_dir,
                interval_ms = cfg.stream_deck_link_interval_ms,
                state_every_ms = cfg.stream_deck_link_state_ms,
            }, log)
        end)
        if not okLink then log("Stream Deck link failed to start: " .. tostring(errLink)) end
    end

    -- In-game panel (F9 or the "SkiPanel" tab on screen): the same commands and live values (skipanel/panel.lua).
    if cfg.panel ~= false then
        local okPanel, errPanel = pcall(function() require("skipanel.panel").start(commands, states, cfg, log) end)
        if not okPanel then log("Panel failed to start: " .. tostring(errPanel)) end
    end

    -- Daylight trail hours keep themselves up to date (and put the player's hours back after switching off).
    local okDay, errDay = pcall(trails.startDaylight)
    if not okDay then log("Daylight hours failed to start: " .. tostring(errDay)) end

    -- Calm winds keeps new forecast slots capped (and puts slots' own wind back after switching off).
    local okWind, errWind = pcall(wind.start)
    if not okWind then log("Calm winds failed to start: " .. tostring(errWind)) end

    -- Usage log: trail and lift use every quarter game hour (skipanel/features/usage.lua).
    local okUsage, errUsage = pcall(usage.start)
    if not okUsage then log("Usage log failed to start: " .. tostring(errUsage)) end

    -- Faster chairs: re-applied after a save is loaded (skipanel/features/lifts.lua).
    local okLifts, errLifts = pcall(lifts.start)
    if not okLifts then log("Faster chairs check failed to start: " .. tostring(errLifts)) end

    -- The Apres Party gives a borrowed campaign slot back once it's over.
    local okParty, errParty = pcall(marketing.start)
    if not okParty then log("Apres Party check failed to start: " .. tostring(errParty)) end

    -- Snow report: sets this month's guest demand from conditions while on (skipanel/features/snowreport.lua).
    local okReport, errReport = pcall(snowreport.start)
    if not okReport then log("Snow report failed to start: " .. tostring(errReport)) end

    -- After a reload in the same game run: put back the holds and loops SkiPanel had running. The game kept
    -- the changed values themselves; their originals came back with the saved sections.
    if okSaved and reloaded then
        log("Reloaded: remembered " .. table.concat(require("skipanel.saved").names(), ", "))
        ExecuteInGameThreadWithDelay(1000, function()
            local restored = {}
            for _, resume in ipairs({ weather.resume, money.resume, snow.resume }) do
                local ok, msg = pcall(resume)
                if not ok then log("Restore failed: " .. tostring(msg))
                elseif msg then restored[#restored + 1] = msg end
            end
            if #restored > 0 then log("Restored after reload: " .. table.concat(restored, "; ")) end
        end)
    end
end)
if not okCmd then log("Commands failed to start: " .. tostring(errCmd)) end

if cfg.dev_bridge == true then
    local okBridge, errBridge = pcall(function()
        if MOD_DIR == nil then error("could not work out the mod folder from " .. source) end
        require("skipanel.devbridge").start(MOD_DIR, cfg.dev_bridge_interval_ms, log)
    end)
    if not okBridge then log("Dev bridge failed to start: " .. tostring(errBridge)) end
end
