-- Trails. Verified live on CL9963 (2026-12-19):
--   UTrailMapSubsystem:SetTrailDisabled(id, bool) closes/opens a trail at once (IsTrailDisabled agrees).
--   SetTrailGroomed(id, bool) flips FTrailInfo.bIsGroomed at once. Whether that grooms the snow surface is
--   unconfirmed: real grooming is done by snowcats and stored in the snow sim's textures, which Lua can't reach.
--   Bowls can't be groomed (ETrailShape.Bowl = 1), so they are skipped.
local game = require("skipanel.game")

local M = {}

local SHAPE_BOWL = 1

local function eachTrail(fn)
    local tm = game.require("TrailMapSubsystem")
    local list = {}
    tm.RegisteredTrails:ForEach(function(key, value)
        local info = value:get()
        list[#list + 1] = {
            id = key:get(),
            name = info.DisplayName:ToString(),
            shape = info.Shape,
            groomed = info.bIsGroomed,
            disabled = info.bManuallyDisabled,
        }
    end)
    -- Change after reading, so the map isn't modified while it is being walked.
    for _, trail in ipairs(list) do fn(tm, trail) end
    return #list
end

function M.status()
    local open, closed, groomed = 0, 0, 0
    local total = eachTrail(function(_, t)
        if t.disabled then closed = closed + 1 else open = open + 1 end
        if t.groomed then groomed = groomed + 1 end
    end)
    return string.format("%d trails: %d open, %d closed, %d marked groomed", total, open, closed, groomed)
end

-- Live values for the Stream Deck link.
function M.state()
    local s = { open = 0, closed = 0, groomed = 0 }
    s.total = eachTrail(function(_, t)
        if t.disabled then s.closed = s.closed + 1 else s.open = s.open + 1 end
        if t.groomed then s.groomed = s.groomed + 1 end
    end)
    return s
end

function M.setAllOpen(open)
    local changed = 0
    eachTrail(function(tm, t)
        if t.disabled == open then
            tm:SetTrailDisabled(t.id, not open)
            changed = changed + 1
        end
    end)
    return string.format("%s %d trail(s). %s", open and "Opened" or "Closed", changed, M.status())
end

function M.setAllGroomed(groomed)
    local changed, bowls = 0, 0
    eachTrail(function(tm, t)
        if t.shape == SHAPE_BOWL then
            bowls = bowls + 1
        elseif t.groomed ~= groomed then
            tm:SetTrailGroomed(t.id, groomed)
            changed = changed + 1
        end
    end)
    return string.format("Marked %d trail(s) %s%s. %s", changed, groomed and "groomed" or "ungroomed",
        bowls > 0 and (" (" .. bowls .. " bowl(s) skipped)") or "", M.status())
end

return M
