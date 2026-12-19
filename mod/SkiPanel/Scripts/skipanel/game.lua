-- Access to the game's world subsystems. Each getter returns a valid object or nil.
local M = {}

local cache = {}

local function valid(obj)
    return obj ~= nil and obj.IsValid ~= nil and obj:IsValid()
end
M.valid = valid

-- Returns the live subsystem by short class name, e.g. M.get("EconomySubsystem").
-- The result is cached until it stops being valid (a new resort loads a new one).
function M.get(className)
    local obj = cache[className]
    if valid(obj) then return obj end
    obj = FindFirstOf(className)
    if not valid(obj) then
        cache[className] = nil
        return nil
    end
    cache[className] = obj
    return obj
end

-- Same as get, but raises a readable error when no resort is loaded.
function M.require(className)
    local obj = M.get(className)
    if obj == nil then error(className .. " not found (is a resort loaded?)", 2) end
    return obj
end

function M.formatMoney(amount)
    local s = tostring(math.floor(math.abs(amount)))
    local withCommas = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (amount < 0 and "-$" or "$") .. withCommas
end

return M
