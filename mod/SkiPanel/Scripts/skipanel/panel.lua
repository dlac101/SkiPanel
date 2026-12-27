-- SkiPanel's in-game panel: a drawer on the right edge with two tabs (Mountain, Business), opened with F9 or
-- the small "SkiPanel" tab on screen. A second way in next to the Stream Deck: every control runs the same
-- sp command a deck key does (commands.run) and reads the same state() functions, so a switch always shows what
-- the game is doing, not what was last pressed.
--
-- Built on the vendored ModMenu library (skipanel/vendor/ModMenu, MIT), as the Manor Lords panel was. Rules this
-- file follows: game-thread timers only, every engine touch in a pcall, nothing kept across a world change.
--
-- What the panel shows is the table SECTIONS below: plain words only, the details live in the tooltips.
local M = {}

local theme = require("skipanel.paneltheme")

local TABS = { "Mountain", "Business" }
local REFRESH_MS = 500 -- live values while the drawer is open
local STATUS_SECONDS = 12 -- how long a result stays in the status line
local IDLE_HINT = "Point at anything to see what it does."
local WRAP = 46 -- tooltip line length (the engine's tooltip doesn't wrap by itself)

local log = function(message) print("[SkiPanel] " .. tostring(message) .. "\n") end
local ModMenu, commands, readers = nil, nil, nil
local state = {} -- latest values by group (money, weather, ...); a group is nil when its reader failed
local shown = {} -- what each live widget shows now, so only changes are written
local status = { text = "", untilClock = 0 }

------------------------------------------------------------------------------------------------
-- Words
------------------------------------------------------------------------------------------------
local function wrap(text)
    local lines = {}
    for paragraph in (text .. "\n"):gmatch("(.-)\n") do
        local line = ""
        for word in paragraph:gmatch("%S+") do
            if line ~= "" and #line + 1 + #word > WRAP then
                lines[#lines + 1] = line
                line = word
            else
                line = line == "" and word or (line .. " " .. word)
            end
        end
        lines[#lines + 1] = line
    end
    return table.concat(lines, "\n")
end

local function compact(n)
    local abs = math.abs(n)
    local function fmt(v, unit)
        local digits = v >= 100 and 0 or (v >= 10 and 1 or 2)
        local s = string.format("%." .. digits .. "f", v)
        if s:find("%.") then s = s:gsub("0+$", ""):gsub("%.$", "") end
        return s .. unit
    end
    if abs >= 1e9 then return fmt(abs / 1e9, "B") end
    if abs >= 1e6 then return fmt(abs / 1e6, "M") end
    if abs >= 1e4 then return fmt(abs / 1e3, "K") end
    local s = tostring(math.floor(abs + 0.5))
    return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
local function money(n) return (n < 0 and "-$" or "$") .. compact(n) end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
local function round(n) return math.floor(n + 0.5) end

local SESSION = "\nLasts until you quit the game. It is not written into your save."
local SAVED = "\nThis is written into your save, like the game's own settings."
local PICK_TRAIL = "\nWorks on the trail you have open in the game: click a trail first."
local PICK_LIFT = "\nWorks on the lift you have open in the game: click a chairlift first."
local function weatherTip(what, snow)
    return "Changes the weather to " .. what .. " right away and keeps it for about 6 game hours. After that the "
        .. "game's own forecast carries on."
        .. (snow and "\nSkiPanel also keeps it cold enough that it falls as snow, not rain." or "")
end

------------------------------------------------------------------------------------------------
-- Readouts (each returns the line to show; s = state)
------------------------------------------------------------------------------------------------
local R = {}

function R.weather(s)
    local w = s.weather
    if not w then return "Weather: not available" end
    if (w.nextChange or 0) < 0.1 then return string.format("%s, %d°F. Changing soon", w.name, round(w.tempF)) end
    return string.format("%s, %d°F. Next change in %.1f h", w.name, round(w.tempF), w.nextChange)
end

function R.temp(s)
    local w = s.weather
    if not w then return "?" end
    return round(w.tempF) .. "°F"
end

function R.tempNote(s)
    local w = s.weather
    if not w then return "" end
    if w.heldF == nil then return "The game is setting the temperature." end
    if w.auto then return "Kept cold so the forced snow stays snow." end
    return "Held at " .. round(w.heldF) .. "°F until you release it."
end

function R.snow(s)
    local n = s.snow
    if not n then return "Snowblowers: not available" end
    if n.count == 0 then return "No snowblowers built yet" end
    return string.format("%d of %s running", n.blowing, plural(n.count, "snowblower", "snowblowers"))
end

function R.wind(s)
    local w = s.wind
    if not w then return "Wind: not available" end
    local lifts = w.slowed > 0 and (plural(w.slowed, "lift", "lifts") .. " slowed by wind") or "no lifts slowed"
    return string.format("Wind %d mph, %s", round(w.mph), lifts)
end

function R.trails(s)
    local t = s.trails
    if not t then return "Trails: not available" end
    return string.format("%d open, %d closed, %d groomed", t.open, t.closed, t.groomed)
end

function R.trail(s)
    local l, b = s.lights, s.blowers
    local name = (l and l.selected) or (b and b.selected)
    if not name then return "No trail selected. Click one in the game." end
    if (l and l.same) or (b and b.same) then
        return name .. ": " .. ((l and l.same) or b.same) .. " trails share this name. Rename one first."
    end
    local parts = {}
    if l and l.lit ~= nil then parts[#parts + 1] = l.lit .. "% lit" end
    if b and b.covered ~= nil then parts[#parts + 1] = b.covered .. "% snowmaking" end
    return name .. (#parts > 0 and (": " .. table.concat(parts, ", ")) or "")
end

function R.lift(s)
    local l = s.lifts
    if not l or not l.selected then return "No lift selected. Click one in the game." end
    if l.same then return l.selected .. ": " .. l.same .. " lifts share this name. Rename one first." end
    local parts = {}
    if l.interval then
        local faster = l.own and l.interval < l.own - 0.01
        parts[#parts + 1] = string.format("a chair every %.1f s%s", l.interval, faster and " (faster)" or "")
    end
    if l.wait and l.wait > 0 then
        parts[#parts + 1] = l.wait >= 60 and ("wait " .. round(l.wait / 60) .. " min") or ("wait " .. round(l.wait) .. " s")
    else
        parts[#parts + 1] = "no line"
    end
    return l.selected .. ": " .. table.concat(parts, ", ")
end

function R.speed(s)
    local t = s.speed
    if not t then return "" end
    if t.heldRate then return (t.paused and "Paused. " or "") .. "Running at " .. t.heldRate .. "x" end
    return t.paused and "Paused" or "The game's own speed buttons are in charge"
end

function R.money(s)
    local m = s.money
    if not m then return "Balance: not available" end
    local loans = m.loans > 0 and (plural(m.loans, "loan", "loans") .. ", " .. money(m.loanTotal)) or "no loans"
    return money(m.balance) .. " in the bank, " .. loans
end

function R.tickets(s)
    local m = s.marketing
    if not m then return "Tickets: not available" end
    return string.format("Day ticket %s, demand %d%%", money(m.ticket), round(m.demand * 100))
end

function R.guests(s)
    local g = s.guests
    if not g then return "Guests: not available" end
    local happy = g.happiness and string.format(", %d%% happy", round(g.happiness * 100)) or ""
    return plural(g.count, "guest", "guests") .. " on the mountain" .. happy
end

-- The game counts levels from 0 and its top bar shows one more ("Lv 14" when GetCurrentLevel is 13, seen 2026-12-26).
local function shownLevel(n) return (tonumber(n) or 0) + 1 end

function R.level(s)
    local p = s.progress
    if not p then return "Level: not available" end
    if p.max then return "Level " .. shownLevel(p.level) .. " (the highest)" end
    return string.format("Level %d, %s of %s XP", shownLevel(p.level), compact(p.xp), compact(p.next))
end

function R.promote(s)
    local n = s.staff and s.staff.promotions
    if n == nil then return "" end
    return n > 0 and (plural(n, "person is", "people are") .. " ready for promotion") or "Nobody is ready for promotion"
end

function R.ads(s)
    local m = s.marketing
    if not m then return "Campaigns: not available" end
    if m.running > 0 then
        return string.format("%s running, %.1f h left", plural(m.running, "campaign", "campaigns"), m.left)
    end
    return "No campaign running, " .. m.available .. " ready"
end

-- Demolish needs two presses: the first shows what would go, the second (within 10 s) does it.
function R.demolish(s)
    local d = s.demolish
    if not d or not d.selected then return "Demolish trail" end
    if d.armed == nil then return "Demolish " .. d.selected end
    return "Press again to demolish (" .. d.armed .. " s)"
end

function R.demolishNote(s)
    local d = s.demolish
    if not d or not d.selected or d.armed == nil then return "" end
    local gear = {}
    if (d.lights or 0) > 0 then gear[#gear + 1] = plural(d.lights, "light", "lights") end
    if (d.blowers or 0) > 0 then gear[#gear + 1] = plural(d.blowers, "snowblower", "snowblowers") end
    return d.selected .. " would go" .. (#gear > 0 and (", with " .. table.concat(gear, " and ")) or "") .. "."
end

------------------------------------------------------------------------------------------------
-- The panel, top to bottom. Kinds:
--   read   a live line                          { "read", id, fn, tip }
--   note   a quiet live line (hidden when "")   { "note", id, fn }
--   hint   fixed quiet text                     { "hint", text }
--   row    buttons side by side                 { "row", { id, label, cmd, tip }, ... }
--   switch on / off, follows the game           { "switch", id, label, on, off, isOn(s), tip }
--   step   label  [less] value [more]           { "step", id, label, less = {...}, more = {...}, value = fn }
--   danger a red two-press button               { "danger", id, labelFn, cmd, tip }
------------------------------------------------------------------------------------------------
-- Text size (the "This panel" section at the end of each tab). stepSize is filled in by M.start.
local SIZES = { 0.6, 0.7, 0.8, 0.9, 1, 1.15, 1.3, 1.45, 1.6 }
local stepSize = function() end
function R.textSize() return string.format("%d%%", math.floor(theme.SCALE * 100 + 0.5)) end
local function sizeSection(id, tab)
    return { id = id, tab = tab, title = "This panel", items = {
        { "step", "textsize", "Text size", value = R.textSize,
            less = { "Smaller", function() stepSize(-1) end, "Makes the panel's text and buttons smaller. The panel gets narrower with it. Your choice is remembered." },
            more = { "Larger", function() stepSize(1) end, "Makes the panel's text and buttons larger. The panel gets wider with it. Your choice is remembered." } },
    } }
end

local SECTIONS = {
    { id = "weather", tab = "Mountain", title = "Weather", items = {
        { "read", "weather", R.weather, "The weather right now, the temperature, and how long until the forecast changes it." },
        { "row",
            { "sunny", "Sunny", "weather sunny 6", weatherTip("sunny") },
            { "cloudy", "Cloudy", "weather cloudy 6", weatherTip("cloudy") },
            { "snowing", "Snow", "weather snow 6", weatherTip("snow", true) },
            { "blizzard", "Blizzard", "blizzard 6", weatherTip("a blizzard", true) .. "\nLifts may close for wind during a blizzard." } },
        { "step", "temp", "Temperature", value = R.temp,
            less = { "Colder", "temp down", "Holds the temperature 5°F colder, down to -20°F. SkiPanel keeps it there until you release it.\nGood to know: snowblowers only run below 28°F." },
            more = { "Warmer", "temp up", "Holds the temperature 5°F warmer, up to 60°F. SkiPanel keeps it there until you release it.\nAbove freezing, snow turns to rain and snowblowers stop." } },
        { "note", "tempnote", R.tempNote },
        { "row", { "temprelease", "Let the game set the temperature", "temp off", "Releases a held temperature, so the game's own weather takes over again." } },
    } },
    { id = "snow", tab = "Mountain", title = "Snowmaking and wind", items = {
        { "read", "snow", R.snow, "How many of your snowblowers are making snow right now." },
        { "row", { "makesnow", "Make snow now", "snow start", "Starts every snowblower now, without waiting for their automation.\nSnowblowers need cold weather: by default they only run below 28°F. Use Colder first if it is too warm." } },
        { "switch", "freesnow", "Free snowmaking", "snow free on", "snow free off", function(s) return s.snow and s.snow.free end,
            "Snowmaking costs nothing while this is on." .. SESSION },
        { "switch", "snowx10", "Ten times the snow", "snow boost 10", "snow boost off", function(s) return s.snow and s.snow.boost ~= 1 end,
            "Every snowblower makes ten times as much snow while this is on." .. SESSION },
        { "read", "wind", R.wind, "The wind speed, and how many lifts are running slow or closed because of it." },
        { "switch", "calm", "Calm winds", "wind calm on", "wind calm off", function(s) return s.wind and s.wind.calm end,
            "Keeps the wind at 10 mph or less, so lifts stop slowing down or closing for wind. The wind eases off over a game hour or two. Off brings the forecast's own wind back." .. SAVED },
    } },
    { id = "trails", tab = "Mountain", title = "All trails", items = {
        { "read", "trails", R.trails, "How many trails are open, closed and groomed." },
        { "row",
            { "open", "Open all", "trails open", "Opens every trail at once." },
            { "close", "Close all", "trails close", "Closes every trail at once." } },
        { "row",
            { "groom", "Mark all groomed", "trails groom", "Marks every trail as groomed. Bowls can't be groomed.\nThis sets the groomed mark only: the game doesn't let a mod groom the snow itself." },
            { "opening", "Open at 7:30", "trails opening 7:30", "Sets every trail's opening time to 7:30. Closing times stay as they are, and trails that close by then are left alone." .. SAVED } },
        { "switch", "daylight", "Unlit trails close at dusk", "trails daylight on", "trails daylight off", function(s) return s.trails and s.trails.daylight end,
            "Trails without enough lights only open between sunrise and sunset, following the season, so guests stop complaining that trails are too dark. Off gives every trail its own hours back." .. SAVED },
    } },
    { id = "selected", tab = "Mountain", title = "The trail or lift you clicked", items = {
        { "read", "trail", R.trail, "The trail open in the game's trail window, how much of it is lit, and how much of it snowblowers reach." },
        { "row",
            { "lights", "Add lights", "lights place selected", "Lights this trail: places free Tower Lights along its edges, facing the trail, and clears the trees in front of them. A wide trail also gets a row down its middle. Once the trail is lit enough, it stays open into the evening." .. PICK_TRAIL .. "\nThe game keeps running while the lights go in; the line below says when it is done.\nCan't be undone: the lights and the felled trees stay." },
            { "blowers", "Add snowblowers", "blowers place selected", "Places free snowblowers along this trail, aimed into it, and clears the trees between them and the trail." .. PICK_TRAIL .. "\nThe game keeps running while they go in; the line below says when it is done.\nCan't be undone: the snowblowers and the felled trees stay." } },
        { "danger", "demolish", R.demolish, "demolish press", "Removes this trail, with the Tower Lights and snowblowers that serve only this trail. No refund." .. PICK_TRAIL .. "\nPress once to see what would go, then press again within 10 seconds.\nCan't be undone, except by loading an earlier save. Guests may lose their way down if this was their only route." },
        { "note", "demolishnote", R.demolishNote },
        { "read", "lift", R.lift, "The chairlift open in the game's lift window: how often a chair leaves, and how long guests wait in line." },
        { "step", "chairs", "Chairs on the cable",
            less = { "Fewer", "lifts slower selected", "Takes chairs off this lift's cable, one step back toward how it was built." .. PICK_LIFT },
            more = { "More", "lifts faster selected", "Puts more chairs on this lift's cable, so it carries more skiers. Each press is one step; a four-seat chair carried about 58% more riders after the first step. Stays after saving and loading." .. PICK_LIFT .. "\nOnly the first step has been tried much: more chairs may bunch up at the stations." } },
    } },
    { id = "speed", tab = "Mountain", title = "Game speed", items = {
        { "switch", "speed20", "Run at 20x speed", "speed 20 hold", "speed off", function(s) return s.speed and s.speed.heldRate ~= nil end,
            "Runs the game at 20 times normal speed, far faster than the game's own buttons, until you switch it off. Pausing still works." },
        { "note", "speednote", R.speed },
    } },
    sizeSection("size_mountain", "Mountain"),

    { id = "money", tab = "Business", title = "Money", items = {
        { "read", "money", R.money, "Your balance, and how many loans you have and how much they add up to." },
        { "row",
            { "m100k", "+$100K", "money 100000", "Adds $100,000 to your balance." },
            { "m1m", "+$1M", "money 1000000", "Adds $1,000,000 to your balance." },
            { "payloans", "Pay off loans", "payloans", "Pays off every loan. SkiPanel adds the money first, so it costs you nothing." } },
        { "switch", "freeze", "Money never goes down", "money freeze on", "money freeze off", function(s) return s.money and s.money.frozen end,
            "Whatever you spend is given back within a second. Income still counts." .. SESSION },
    } },
    { id = "tickets", tab = "Business", title = "Lift tickets", items = {
        { "read", "tickets", R.tickets, "The day ticket's price and the demand it gives. 100% means no guests are put off by the price." },
        { "row",
            { "ticketnormal", "Best price", "tickets neutral", "Sets the day ticket to the highest price that doesn't put any guests off." },
            { "ticketmax", "Highest price", "tickets max", "Sets the day ticket to the highest price the game allows. Fewer guests come at that price." } },
    } },
    { id = "guests", tab = "Business", title = "Guests", items = {
        { "read", "guests", R.guests, "How many guests are on the mountain and how happy they are." },
        { "row", { "cheer", "Cheer everyone up", "guests cheer", "Makes every guest on the mountain happy right now. Guests who arrive later aren't affected." } },
        { "switch", "moreguests", "Twice as many guests", "guests more", "guests more off", function(s) return s.guests and s.guests.more ~= nil end,
            "Doubles how many guests want to come, in every month. The extra guests arrive with the next wave. Off brings the game's own numbers back." },
        { "switch", "snowreport", "Guests follow the snow report", "snowreport on", "snowreport off", function(s) return s.snowreport and s.snowreport.on end,
            "How many guests come depends on conditions instead of the calendar: how many lifts are open, how fresh the snow is, and today's weather. Rain and slush keep people away." },
    } },
    { id = "level", tab = "Business", title = "Reputation", items = {
        { "read", "level", R.level, "Your resort's reputation level and the XP toward the next one." },
        { "row",
            { "xp", "+1,000 XP", "xp 1000", "Adds 1,000 reputation XP." },
            { "almost", "Almost there", "almostlevel", "Sets your XP to 1 short of the next level, so the next thing you earn levels you up the normal way, with the game's own celebration." },
            { "levelup", "Level up", "levelup", "Takes your resort to the next reputation level right away." } },
    } },
    { id = "staff", tab = "Business", title = "Staff", items = {
        { "switch", "tireless", "Staff never get tired", "staff tireless on", "staff tireless off", function(s) return s.staff and s.staff.tireless end,
            "Staff never run out of stamina." .. SESSION },
        { "switch", "staffrest", "Staff rest ten times faster", "staff rest 10", "staff rest off", function(s) return s.staff and (s.staff.restFactor or 1) > 1 end,
            "Staff get their stamina back ten times as fast when they take a break." .. SESSION },
        { "switch", "nobreak", "Snowcats never break down", "staff nobreakdowns on", "staff nobreakdowns off", function(s) return s.staff and s.staff.noBreakdowns end,
            "Snowcats stop breaking down." .. SESSION },
        { "switch", "staffxp", "Staff learn ten times faster", "staff xp 10", "staff xp 1", function(s) return s.staff and s.staff.xpFactor > 1 end,
            "Staff earn experience ten times as fast, so promotions come sooner." .. SESSION },
        { "switch", "perbldg", "Twice the staff per building", "staff perbuilding 2", "staff perbuilding off", function(s) return s.staff and (s.staff.perBuilding or 1) > 1 end,
            "Each building can take twice as many staff." .. SESSION },
        { "read", "promote", R.promote, "How many of your staff have earned a promotion." },
        { "row", { "promotebtn", "Promote everyone who is ready", "staff promote", "Promotes everyone who is ready and picks each person's new skill for you: guest happiness and faster repairs first, stamina skills last." } },
    } },
    { id = "ads", tab = "Business", title = "Marketing", items = {
        { "read", "ads", R.ads, "How many marketing campaigns are running and how long they have left." },
        { "row",
            { "powder", "Powder", "campaign powder", "Starts the Powder Chasers campaign for free, even if you already used it." },
            { "vip", "VIP", "campaign vip", "Starts the VIP Experience campaign for free, even if you already used it. It has to be one of this season's campaigns." },
            { "apres", "Après Party", "campaign apres", "Throws an Après Party for free, in any season: more guests and a lively bar crowd for 8 game hours." } },
        { "row", { "extend", "Add 24 hours to running campaigns", "campaign extend 24", "Adds 24 game hours to every campaign that is running." } },
    } },
    sizeSection("size_business", "Business"),
}

------------------------------------------------------------------------------------------------
-- Running commands
------------------------------------------------------------------------------------------------
local function setStatus(text, bad)
    text = tostring(text or ""):gsub("^%s+", "")
    text = text:match("^[^\n]*") or ""
    if #text > 150 then text = text:sub(1, 147) .. "..." end
    status.text, status.untilClock, status.bad = text, os.clock() + STATUS_SECONDS, bad == true
end

local function run(text)
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    local name = table.remove(words, 1)
    local first = true
    local ok = commands.run(name, words, function(message)
        log(message)
        -- A late reply (a queued request the game answers a moment later) replaces the first line.
        setStatus(message, false)
        first = false
    end)
    if not ok then status.bad = true end
    if ok and first then setStatus("Done.", false) end
    M.refresh()
end

------------------------------------------------------------------------------------------------
-- Building the sections for ModMenu
------------------------------------------------------------------------------------------------
local live = {} -- { section, id, kind = "label" | "switch" | "button", fn, tone }

local function button(sectionId, spec, extra)
    local item = { type = "button", id = spec[1], label = spec[2], tooltip = wrap(spec[4] or ""), fill = true,
        onClick = function() if type(spec[3]) == "function" then spec[3]() else run(spec[3]) end end }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

local function buildItems(section)
    local items = {}
    for _, spec in ipairs(section.items) do
        local kind = spec[1]
        if kind == "read" then
            items[#items + 1] = { type = "label", id = spec[2], label = " ", size = "item", tone = "value", tooltip = wrap(spec[4] or "") }
            live[#live + 1] = { section = section.id, id = spec[2], kind = "label", fn = spec[3] }
        elseif kind == "note" then
            items[#items + 1] = { type = "label", id = spec[2], label = "" }
            live[#live + 1] = { section = section.id, id = spec[2], kind = "label", fn = spec[3] }
        elseif kind == "hint" then
            items[#items + 1] = { type = "label", label = spec[2] }
        elseif kind == "row" then
            local row = { type = "row", items = {} }
            for i = 2, #spec do row.items[#row.items + 1] = button(section.id, spec[i]) end
            items[#items + 1] = row
        elseif kind == "switch" then
            local id, label, on, off, isOn, tip = spec[2], spec[3], spec[4], spec[5], spec[6], wrap(spec[7] or "")
            items[#items + 1] = { type = "row", items = {
                { type = "label", id = id .. "_label", label = label, size = "item", fill = true, tooltip = tip },
                { type = "button", id = id, label = "Off", width = theme.SWITCH_WIDTH, tooltip = tip,
                    onClick = function() run(isOn(state) and off or on) end },
            } }
            live[#live + 1] = { section = section.id, id = id, kind = "switch", fn = isOn }
        elseif kind == "step" then
            local id, label = spec[2], spec[3]
            local row = { type = "row", items = {
                { type = "label", label = label, size = "item", fill = true },
                button(section.id, { id .. "_less", spec.less[1], spec.less[2], spec.less[3] }, { fill = false, width = theme.STEP_WIDTH }),
            } }
            if spec.value then
                row.items[#row.items + 1] = { type = "label", id = id .. "_value", label = " ", size = "item", tone = "value",
                    width = theme.STEP_VALUE_WIDTH, justify = "center" }
                live[#live + 1] = { section = section.id, id = id .. "_value", kind = "label", fn = spec.value }
            end
            row.items[#row.items + 1] = button(section.id, { id .. "_more", spec.more[1], spec.more[2], spec.more[3] },
                { fill = false, width = theme.STEP_WIDTH })
            items[#items + 1] = row
        elseif kind == "danger" then
            items[#items + 1] = { type = "row", items = {
                button(section.id, { spec[2], "Demolish trail", spec[4], spec[5] }, { variant = "danger" }) } }
            live[#live + 1] = { section = section.id, id = spec[2], kind = "button", fn = spec[3] }
        end
    end
    return items
end

------------------------------------------------------------------------------------------------
-- Live values
------------------------------------------------------------------------------------------------
local function readState()
    local fresh = {}
    for name, reader in pairs(readers) do
        local ok, value = pcall(reader)
        if ok then fresh[name] = value end
    end
    state = fresh
end

local function write(key, value, apply)
    if shown[key] == value then return end
    if pcall(apply) then shown[key] = value end
end

--- Reads the game and writes what changed into the open drawer. Game thread only.
function M.refresh()
    if ModMenu == nil or not ModMenu.IsOpen() then return end
    readState()
    for _, c in ipairs(live) do
        local ok, value = pcall(c.fn, state)
        local key = c.section .. "/" .. c.id
        if c.kind == "label" then
            local text = ok and tostring(value or "") or ""
            write(key, text, function() ModMenu.SetLabel(c.section, c.id, text) end)
        elseif c.kind == "button" then
            local text = ok and tostring(value or "") or ""
            write(key, text, function() ModMenu.SetButtonLabel(c.section, c.id, text) end)
        elseif c.kind == "switch" then
            local on = ok and value and true or false
            write(key, on, function()
                ModMenu.SetButtonLabel(c.section, c.id, on and "On" or "Off")
                ModMenu.SetButtonActive(c.section, c.id, on)
            end)
        end
    end
    local busy = os.clock() < status.untilClock and status.text ~= ""
    local text = busy and status.text or IDLE_HINT
    local tone = not busy and "muted" or (status.bad and "bad" or "good")
    write("status", text .. tone, function()
        ModMenu.SetLabel("status", "line", text)
        ModMenu.SetLabelTone("status", "line", tone)
    end)
end

------------------------------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------------------------------
local function resortLoaded()
    local ok, obj = pcall(FindFirstOf, "EconomySubsystem")
    return ok and obj ~= nil and obj:IsValid()
end

--- commandRegistry = skipanel.commands; stateReaders = { money = money.state, ... } (as the Stream Deck link gets).
function M.start(commandRegistry, stateReaders, cfg, setLog)
    if setLog then log = setLog end
    commands, readers = commandRegistry, stateReaders
    cfg = cfg or {}
    local keyName = cfg.panel_key or "F9"

    ModMenu = require("skipanel.vendor.ModMenu.ModMenu")
    -- Text size: what the Smaller / Larger buttons last chose (kept across game restarts), else the config value.
    local remembered = nil
    pcall(function() remembered = require("skipanel.saved").lasting("panel") end)
    pcall(function() theme.setScale((remembered and remembered.text_size) or cfg.panel_text_size) end)
    theme.cleanup(log) -- widgets left on screen by a SkiPanel reload

    local opts = theme.init(ModMenu, log)
    opts.title = "SkiPanel"
    -- A new name on every load. The library names its root "ModMenu_Root_<instanceId>_<n>" and n starts again at 1
    -- after a SkiPanel reload, so a fixed id built the new panel over the still-living old one (same name, same
    -- outer). About 90 s later panel presses stopped and the game crashed in Slate (2026-12-26, four crashes).
    opts.instanceId = "SkiPanel_" .. tostring(os.time())
    -- The key is read on the game thread (IsInputKeyDown every 50 ms), never through RegisterKeyBind: UE4SS
    -- runs key-bind callbacks on its own thread, and a widget built there crashed the Manor Lords panel.
    opts.inputBackend = "engine"
    opts.keyName = keyName
    opts.keyHint = keyName
    opts.tabs = TABS
    opts.dock = "right"
    opts.showChrome = false
    opts.showTabStrip = false
    opts.tabStrip = "header"
    opts.tabIconsOff = true
    opts.onTabClick = function(id)
        shown = {}
        ModMenu.SetTab(id)
    end
    opts.closeTip = "Close (" .. keyName .. ")"
    opts.showClose = true
    opts.focusableButtons = false -- a click must not take the keyboard away from the game
    opts.canOpen = function()
        if resortLoaded() then return true end
        return false, "no resort loaded"
    end
    ModMenu.Init(opts)

    local function registerAll()
        live, shown = {}, {}
        ModMenu.Register({ id = "status", tab = "*", pinned = true, title = "", items = {
            { type = "label", id = "line", label = IDLE_HINT, size = "item", tone = "muted" },
        } })
        for _, section in ipairs(SECTIONS) do
            ModMenu.Register({ id = section.id, tab = section.tab, title = section.title, items = buildItems(section) })
        end
    end
    registerAll()

    -- Smaller / Larger: the next size in SIZES. The drawer is rebuilt at the new size a moment after the click
    -- (never inside it: the library is still walking the controls it would replace).
    local resizing = false
    stepSize = function(dir)
        if resizing then return end
        local at = 1
        for i, v in ipairs(SIZES) do
            if math.abs(v - theme.SCALE) < math.abs(SIZES[at] - theme.SCALE) then at = i end
        end
        local size = SIZES[at + dir]
        if size == nil then
            setStatus(dir < 0 and "That is the smallest size." or "That is the largest size.", false)
            return
        end
        resizing = true
        ExecuteInGameThreadWithDelay(50, function()
            resizing = false
            local ok, err = pcall(function()
                theme.setScale(size)
                local fresh = theme.init(ModMenu, log)
                local again = { tabMetrics = fresh.tabMetrics, widthPx = fresh.widthPx }
                for k in pairs(theme.FONTS) do again[k] = fresh[k] end
                ModMenu.Init(again)
                ModMenu.SetLayout({ widthPx = theme.WIDTH })
                registerAll()
                if remembered then
                    remembered.text_size = size
                    require("skipanel.saved").save()
                end
                setStatus("Text size " .. R.textSize() .. ".", false)
                M.refresh()
            end)
            if not ok then log("Panel: text size change failed: " .. tostring(err)) end
        end)
    end

    ModMenu.OnOpen(function()
        shown = {}
        pcall(M.refresh)
    end)
    LoopInGameThreadWithDelay(REFRESH_MS, function()
        local ok, err = pcall(M.refresh)
        if not ok and cfg.debug then log("Panel refresh failed: " .. tostring(err)) end
    end)

    -- Click-through. The menu library's root widget covers the whole screen and, while it is Visible, it swallows
    -- every click meant for the game's own HUD (speed buttons, dock, pause menu). Showing it as
    -- SelfHitTestInvisible (4) frees the HUD but then the drawer gets no clicks or hover either (seen in game,
    -- 2026-12-26). So: Visible (0) only while the mouse is over the drawer, 4 everywhere else.
    local rootWidget, layoutLib = nil, nil
    local function isValid(o)
        local ok, r = pcall(function() return o ~= nil and o:IsValid() end)
        return ok and r == true
    end
    -- Left button. A press on the drawer does not reach its buttons natively (IsPressed stays false and the player
    -- controller does not see the button either, although hover works; cause not found, 2026-12-26). UE4SS sees
    -- the mouse button regardless, so its key bind sets a flag (it runs off the game thread: nothing else may
    -- happen there) and the loop below hands the click to the menu library, which gives it to the control under
    -- the mouse. The library is built for both signals at once, so a native press would not count twice.
    local lmbSeen = false
    local okBind, bindErr = pcall(function()
        RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, function() lmbSeen = true end)
    end)
    if not okBind then log("Panel: no left-button bind: " .. tostring(bindErr)) end
    LoopInGameThreadWithDelay(33, function()
        pcall(function()
            if lmbSeen then
                lmbSeen = false
                if ModMenu.IsOpen() then ModMenu.PressMouse() end
            end
            if cfg.panel_click_through == false or _G.SKIPANEL_NO_CLICK_THROUGH or not ModMenu.IsOpen() then return end
            if not isValid(rootWidget) then
                rootWidget = nil
                for _, w in ipairs(FindAllOf("UserWidget") or {}) do
                    if isValid(w) and w:GetFullName():find("ModMenu_Root_SkiPanel", 1, true) and w:IsInViewport() then rootWidget = w end
                end
                if rootWidget == nil then return end
            end
            if not isValid(layoutLib) then layoutLib = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary") end
            local pc = require("UEHelpers.UEHelpers").GetPlayerController()
            local size, scale = layoutLib:GetViewportSize(pc), layoutLib:GetViewportScale(pc)
            local mouse = layoutLib:GetMousePositionOnViewport(pc)
            if scale == nil or scale <= 0 then scale = 1 end
            local right = size.X / scale - theme.EDGE
            local over = mouse.X >= right - theme.WIDTH - 2 and mouse.X <= right + 2
                and mouse.Y >= theme.TOP - 2 and mouse.Y <= size.Y / scale - theme.BOTTOM + 2
            local want = over and 0 or 4
            if rootWidget:GetVisibility() ~= want then rootWidget:SetVisibility(want) end
        end)
    end)

    if cfg.panel_screen_tab ~= false then
        require("skipanel.paneltab").start({
            label = "SkiPanel",
            tip = "Open SkiPanel (" .. keyName .. ")",
            isOpen = function() return ModMenu.IsOpen() end,
            canShow = resortLoaded,
            onClick = function() ModMenu.Toggle() end,
        }, theme, log)
    end
    log("Panel ready: " .. keyName .. " opens it.")
end

M._sections = SECTIONS -- offline tests
M._readouts = R
M._wrap = wrap

return M
