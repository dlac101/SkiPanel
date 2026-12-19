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
-- available again first (bUsed = false).
function M.launch(query)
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
