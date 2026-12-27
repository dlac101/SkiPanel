-- Marketing campaigns and ticket prices, both in UEconomySubsystem. Read live on CL9963 (2026-12-19):
--   SeasonCampaigns (TArray<FMarketingCampaign>: DisplayName, Cost, GuestBonusPct, SkillBias, ApresBias,
--   DurationHours, EndGameHours, bUsed): Powder Chasers $500 +19% 4 h, VIP Experience $16,000 +8% 71 h,
--   Apres Party $500 +16% 8 h. IsCampaignRunning(i) and GetCampaignRemainingHours(i) take a 0-based index.
--   GetTicketPrice() (day ticket) $120, GetNeutralTicketPrice() 120, GetMaxTicketPrice() 180,
--   GetTicketDemandMultiplier() 1.0. The demand curve (FReputationLevelConfig.TicketElasticity) is only
--   reachable as a copy, so SkiPanel sets prices but can't change how guests react to them.
-- Untested: BP_RequestActivateCampaign(i), reusing a campaign by clearing bUsed, extending one through
-- EndGameHours, and BP_RequestTicketPrice(type, price) (queued like the other BP_Request calls).
local game = require("skipanel.game")
local saved = require("skipanel.saved")

local M = {}

local TICKET_TYPES = { day = 0, half = 1, afternoon = 1, night = 2 }
local TICKET_NAMES = { [0] = "day", [1] = "half-day", [2] = "night" }

-- Campaign names without accents or spaces ("Après Party" -> "aprsparty"), for matching typed names.
local function plain(text) return (text:lower():gsub("[^%a]", "")) end

local function campaigns(econ)
    local list = {}
    econ.SeasonCampaigns:ForEach(function(i, e)
        local c = e:get()
        list[#list + 1] = {
            index = i - 1,
            name = c.DisplayName:ToString(),
            cost = c.Cost,
            bonus = c.GuestBonusPct,
            hours = c.DurationHours,
            used = c.bUsed,
            running = econ:IsCampaignRunning(i - 1),
            left = econ:GetCampaignRemainingHours(i - 1),
            raw = c,
        }
    end)
    return list
end

-- Finds a campaign by number (1-based, as listed) or by the start of its name ("powder", "vip", "apres").
local function find(econ, query)
    local list = campaigns(econ)
    local n = tonumber(query)
    if n ~= nil then
        local c = list[n]
        if c == nil then error("campaign number must be 1 to " .. #list) end
        return c, list
    end
    local q = plain(query or ""):sub(1, 3)
    if q == "" then error("which campaign? sp campaign <number or name>") end
    for _, c in ipairs(list) do
        if plain(c.name):sub(1, 3) == q then return c, list end
    end
    error("no campaign called '" .. tostring(query) .. "'; sp campaign lists them")
end

function M.listCampaigns()
    local econ = game.require("EconomySubsystem")
    local lines = {}
    for i, c in ipairs(campaigns(econ)) do
        local state = c.running and string.format("running, %.1f h left", c.left) or (c.used and "used" or "available")
        lines[#lines + 1] = string.format("%d. %s: %s, +%.0f%% guests for %.0f h (%s)", i, c.name,
            game.formatMoney(c.cost), c.bonus * 100, c.hours, state)
    end
    if #lines == 0 then return "No campaigns this season." end
    return table.concat(lines, "\n")
end

-- Starts a campaign for free: SkiPanel adds its cost first. A campaign already used this season is made
-- available again first (bUsed = false). The Apres Party and Powder Chasers work in any season (below).
local specialOf -- defined with the specials below

function M.launch(query)
    local kind = specialOf(query)
    if kind ~= nil then return M.special(kind) end
    local econ = game.require("EconomySubsystem")
    local c = find(econ, query)
    if c.running then return string.format("%s is already running (%.1f h left).", c.name, c.left) end
    local reused = ""
    if c.used then
        c.raw.bUsed = false
        reused = " (reused)"
    end
    econ:AddFundsWithNotification(c.cost)
    econ:BP_RequestActivateCampaign(c.index)
    return string.format("Launching %s%s for %.0f h, cost %s covered by SkiPanel.", c.name, reused, c.hours,
        game.formatMoney(c.cost))
end

-- Adds `hours` (default 24) to every running campaign.
function M.extend(hours)
    hours = tonumber(hours) or 24
    if hours <= 0 then error("hours must be positive") end
    local econ = game.require("EconomySubsystem")
    local names = {}
    for _, c in ipairs(campaigns(econ)) do
        if c.running then
            c.raw.EndGameHours = c.raw.EndGameHours + hours
            names[#names + 1] = string.format("%s (%.1f h left)", c.name, econ:GetCampaignRemainingHours(c.index))
        end
    end
    if #names == 0 then return "No campaign is running." end
    return string.format("Extended by %g h: %s.", hours, table.concat(names, ", "))
end

-- Special campaigns in any season -----------------------------------------
-- The Apres Party and Powder Chasers are campaigns only some seasons offer. In a season without one, SkiPanel
-- borrows a campaign slot that isn't running (the cheapest), turns it into that campaign, launches it free and
-- puts the slot back as it was once it's over, unused again. Writing a slot's fields and its DisplayName
-- (FText, accents included) was checked live 2026-12-19. The slot is part of the player's save, so its
-- original is kept in a lasting section, per map, until it's back. Powder Chasers' own values change between
-- seasons ($500 +19% 4 h, later $1,500 +12% 4.4 h), so the last ones seen in a season that offers it are kept
-- and used.
M.PARTY = { name = "Apr\195\168s Party", cost = 500, bonus = 0.16, skill = 0.5, apres = 1.0, hours = 8 }
M.POWDER = { name = "Powder Chasers", cost = 1500, bonus = 0.12, skill = 0.8, apres = 0.0, hours = 4.4 }
M.PARTY_START_GRACE_S = 120 -- a launch request still not running after this long is given up and undone

M.SPECIALS = {
    party = { label = "Apres Party", suffix = "", values = M.PARTY, plains = { "aprsparty", "apresparty" },
        crowd = "apres crowd", started = "on" },
    powder = { label = "Powder Chasers", suffix = "#powder", values = M.POWDER, plains = { "powderchasers" },
        crowd = "skilled skiers", started = "running" },
}

-- [map .. suffix] = { index (0-based), orig = the slot's own values, started, asked }. The party's records
-- are keyed by the map alone, as before Powder Chasers joined.
local P = saved.lasting("party")
local SEEN = saved.lasting("campaignsSeen") -- [kind] = values last seen in a season that offers it

local function mapKey(econ)
    local full = econ:GetFullName()
    return full:match("^%S+%s+([^:]+):") or full
end

local function isKind(kind, name)
    local p = plain(name or "")
    for _, want in ipairs(M.SPECIALS[kind].plains) do if p == want then return true end end
    return false
end

specialOf = function(query)
    local q = plain(tostring(query or ""))
    if q == "party" or q:sub(1, 3) == "apr" then return "party" end
    if q:sub(1, 3) == "pow" then return "powder" end
    return nil
end

local function slotAt(econ, index)
    local found = nil
    econ.SeasonCampaigns:ForEach(function(i, e) if i - 1 == index then found = e:get() end end)
    return found
end

local function put(slot, v)
    slot.DisplayName = FText(v.name)
    slot.Cost = v.cost
    slot.GuestBonusPct = v.bonus
    slot.SkillBias = v.skill
    slot.ApresBias = v.apres
    slot.DurationHours = v.hours
    slot.bUsed = v.used
end

local function valuesOf(name, slot, used)
    return { name = name, cost = slot.Cost, bonus = slot.GuestBonusPct, skill = slot.SkillBias,
        apres = slot.ApresBias, hours = slot.DurationHours, used = used }
end

-- Puts a borrowed slot back (only if it still holds the special: a new season or an older save has its own).
local function giveBack(econ, kind, key, why)
    local rec = P[key]
    local slot = slotAt(econ, rec.index)
    local back = slot ~= nil and isKind(kind, slot.DisplayName:ToString())
    if back then put(slot, rec.orig) end
    P[key] = nil
    saved.save()
    print(string.format("[SkiPanel] %s %s%s\n", M.SPECIALS[kind].label, why,
        back and ("; " .. rec.orig.name .. " is back") or ""))
end

-- Run every 10 s: notes when a borrowed special starts, gives the slot back once it's over.
function M.checkParty()
    if next(P) == nil then return end
    local econ = game.get("EconomySubsystem")
    if econ == nil then return end
    local map = mapKey(econ)
    for kind, spec in pairs(M.SPECIALS) do
        local key = map .. spec.suffix
        local rec = P[key]
        if rec ~= nil then
            local slot = slotAt(econ, rec.index)
            if slot == nil or not isKind(kind, slot.DisplayName:ToString()) then
                P[key] = nil -- the season moved on, or a save from before it was launched was loaded
                saved.save()
            elseif econ:IsCampaignRunning(rec.index) then
                if not rec.started then
                    rec.started = true
                    saved.save()
                end
            elseif rec.started then
                giveBack(econ, kind, key, "is over")
            elseif os.time() - (rec.asked or 0) > M.PARTY_START_GRACE_S then
                giveBack(econ, kind, key, "didn't start")
            end
        end
    end
end

-- Launches a special campaign: the season's own if it has one, otherwise in a borrowed slot.
function M.special(kind)
    local spec = M.SPECIALS[kind]
    local econ = game.require("EconomySubsystem")
    local map = mapKey(econ)
    local key = map .. spec.suffix
    local rec = P[key]
    local list = campaigns(econ)
    for _, c in ipairs(list) do
        if isKind(kind, c.name) then
            if c.running then return string.format("%s is already %s (%.1f h left).", c.name, spec.started, c.left) end
            if rec == nil or rec.index ~= c.index then
                -- The season's own: remember its values, then launch it as it is.
                SEEN[kind] = valuesOf(c.name, c.raw, false)
                saved.save()
                local reused = ""
                if c.used then
                    c.raw.bUsed = false
                    reused = " (reused)"
                end
                econ:AddFundsWithNotification(c.cost)
                econ:BP_RequestActivateCampaign(c.index)
                return string.format("Launching the season's %s%s for %.0f h, cost %s covered by SkiPanel.",
                    c.name, reused, c.hours, game.formatMoney(c.cost))
            end
            if not rec.started then return string.format("%s is starting.", spec.label) end
            giveBack(econ, kind, key, "is over") -- ended, not yet given back: do it now and launch a new one
            list = campaigns(econ)
            break
        end
    end

    -- Slots another special has borrowed stay with it, running or not.
    local held = {}
    for _, other in pairs(M.SPECIALS) do
        local r = P[map .. other.suffix]
        if r ~= nil then held[r.index] = true end
    end
    local pick = nil
    for _, c in ipairs(list) do
        if not c.running and not held[c.index] and (pick == nil or c.cost < pick.cost) then pick = c end
    end
    if pick == nil then
        return string.format("Every campaign is running or borrowed, so there's no slot to borrow for %s. Try when one ends.",
            spec.label)
    end
    local slot = pick.raw
    P[key] = { index = pick.index, asked = os.time(), orig = valuesOf(pick.name, slot, slot.bUsed) }
    saved.save()
    local v = SEEN[kind] or spec.values
    put(slot, { name = spec.values.name, cost = v.cost, bonus = v.bonus, skill = v.skill, apres = v.apres,
        hours = v.hours, used = false })
    econ:AddFundsWithNotification(v.cost)
    econ:BP_RequestActivateCampaign(pick.index)
    return string.format("%s on for %g h: +%.0f%% guests, %s. It borrows the %s slot, which comes back unused when it ends. Cost covered by SkiPanel.",
        spec.values.name, v.hours, v.bonus * 100, spec.crowd, pick.name)
end

function M.party() return M.special("party") end

local loop = nil
function M.start()
    if loop ~= nil then return end
    loop = LoopInGameThreadWithDelay(10000, function()
        local ok, err = pcall(M.checkParty)
        if not ok then print("[SkiPanel] Special campaign check failed: " .. tostring(err) .. "\n") end
    end)
end


-- Tickets -------------------------------------------------------------------

function M.ticketStatus()
    local econ = game.require("EconomySubsystem")
    return string.format("Day ticket %s (neutral %s, max %s), demand x%.2f",
        game.formatMoney(econ:GetTicketPrice()), game.formatMoney(econ:GetNeutralTicketPrice()),
        game.formatMoney(econ:GetMaxTicketPrice()), econ:GetTicketDemandMultiplier())
end

-- Sets a ticket price: a number, "max" or "neutral" (the price with normal demand). `kind` is day (default),
-- half or night. onDone(message) reports the result once the game has applied it.
function M.setTicketPrice(price, kind, onDone)
    local econ = game.require("EconomySubsystem")
    local typ = TICKET_TYPES[(kind or "day"):lower()]
    if typ == nil then error("ticket type must be day, half or night") end
    local value
    if price == "max" then
        value = econ:GetMaxTicketPrice()
    elseif price == "neutral" or price == "normal" then
        value = econ:GetNeutralTicketPrice()
    else
        value = tonumber(price)
    end
    if value == nil or value < 0 then error("price must be a number, max or neutral") end
    value = math.floor(value + 0.5)
    econ:BP_RequestTicketPrice(typ, value)
    if onDone and typ == 0 then
        ExecuteInGameThreadWithDelay(1500, function()
            local ok, msg = pcall(M.ticketStatus)
            onDone(ok and ("Now: " .. msg) or ("Ticket check failed: " .. tostring(msg)))
        end)
    end
    return string.format("Setting the %s ticket to %s.", TICKET_NAMES[typ], game.formatMoney(value))
end

-- Live values for the Stream Deck link.
function M.state()
    local econ = game.require("EconomySubsystem")
    local running, left, available = 0, 0, 0
    for _, c in ipairs(campaigns(econ)) do
        if c.running then
            running = running + 1
            if c.left > left then left = c.left end
        elseif not c.used then
            available = available + 1
        end
    end
    return {
        ticket = econ:GetTicketPrice(),
        neutral = econ:GetNeutralTicketPrice(),
        max = econ:GetMaxTicketPrice(),
        demand = econ:GetTicketDemandMultiplier(),
        running = running,
        left = left,
        available = available,
    }
end

return M
