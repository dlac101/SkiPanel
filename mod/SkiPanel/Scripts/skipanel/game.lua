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

-- A Blueprint class by its object path ("/Game/.../BP_X.BP_X_C"), loaded if the game hasn't loaded it yet.
-- A new game loads a building's class only once one is built or its build menu is opened: seen live 2026-12-20,
-- the snowblower class was missing until UE4SS LoadAsset(path) loaded it. Returns the class or nil.
function M.class(path)
    local cls = StaticFindObject(path)
    if valid(cls) then return cls end
    local ok, loaded = pcall(LoadAsset, path)
    if ok and valid(loaded) then return loaded end
    cls = StaticFindObject(path)
    if valid(cls) then return cls end
    return nil
end

-- Console variables (the game's own CVars, e.g. SkiResortSimulator.Guests.TargetOverride), through
-- UKismetSystemLibrary. Reading verified live on CL9963 (2026-12-19); setting goes through
-- ExecuteConsoleCommand, like typing "<name> <value>" in the Unreal console.
local kismetCache = nil
local function kismet()
    if valid(kismetCache) then return kismetCache end
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not valid(ksl) then error("KismetSystemLibrary not found") end
    kismetCache = ksl
    return ksl
end

function M.getCVar(name)
    return kismet():GetConsoleVariableFloatValue(name)
end

function M.setCVar(name, value)
    local pc = FindFirstOf("PlayerController")
    if not valid(pc) then error("no player controller (is a resort loaded?)") end
    kismet():ExecuteConsoleCommand(pc, name .. " " .. tostring(value), pc)
    return M.getCVar(name)
end

function M.formatMoney(amount)
    local s = tostring(math.floor(math.abs(amount)))
    local withCommas = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (amount < 0 and "-$" or "$") .. withCommas
end

return M
