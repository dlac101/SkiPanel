-- The small "SkiPanel" tab at the screen edge: a click opens the panel, so nobody has to know the key.
-- Shown while a resort is loaded and the panel is closed.
--
-- Its own tiny widget (UserWidget > CanvasPanel > Button > TextBlock), built with the same UMG calls the menu
-- library makes. Lua can't bind the button's click event, so a game-thread loop watches IsPressed and acts on
-- the press. After a world change the old widget is gone and a new one is built. Game thread only; every
-- engine touch is pcall'd; three failed builds switch the tab off for the session.
local UEHelpers = require("UEHelpers")

local M = {}

local PREFIX = "SkiPanelTab_"
local VIEWPORT_Z = 900 -- under the panel (the menu library uses 1000+)
local POLL_MS = 33 -- short enough to catch a quick click
local VISIBLE, COLLAPSED, HIT_TEST_INVISIBLE = 0, 1, 3

local log = function(message) print("[SkiPanel] " .. tostring(message) .. "\n") end
local widget, button = nil, nil
local wasDown, showing, failures, ticks = false, nil, 0, 0

local function valid(o)
    local ok, r = pcall(function() return o ~= nil and o:IsValid() end)
    return ok and r == true
end

local function construct(classPath, outer, name)
    local class = StaticFindObject(classPath)
    if not valid(class) then error("class not found: " .. classPath) end
    local object = StaticConstructObject(class, outer, FName(name))
    if not valid(object) then error("could not create " .. name) end
    return object
end

local function build(opts, theme)
    local name = PREFIX .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))
    local outer = UEHelpers.GetGameInstance()
    if not valid(outer) then error("no GameInstance") end

    local hud = construct("/Script/UMG.UserWidget", outer, name)
    local tree = construct("/Script/UMG.WidgetTree", hud, name .. "_Tree")
    hud.WidgetTree = tree
    local canvas = construct("/Script/UMG.CanvasPanel", tree, name .. "_Canvas")
    tree.RootWidget = canvas

    local btn = construct("/Script/UMG.Button", canvas, name .. "_Button")
    pcall(function() btn.IsFocusable = false end)
    pcall(function() btn:SetBackgroundColor(theme.hex(theme.PALETTE.green)) end)
    local text = construct("/Script/UMG.TextBlock", btn, name .. "_Text")
    pcall(function()
        local donor = theme.fontFor(theme.FONTS.fontSection)
        if donor ~= nil then text.Font = donor end
    end)
    pcall(function() text.Font.Size = theme.TAB_FONT or 13 end)
    pcall(function() text:SetColorAndOpacity({ SpecifiedColor = theme.hex(theme.PALETTE.snow), ColorUseRule = 0 }) end)
    text:SetText(FText(opts.label))
    pcall(function() text:SetVisibility(HIT_TEST_INVISIBLE) end)
    btn:SetContent(text)
    pcall(function() btn:SetToolTipText(FText(opts.tip)) end)

    local slot = canvas:AddChildToCanvas(btn)
    local at = theme.TAB_AT or { x = 1.0, y = 0.5, alignX = 1.0, alignY = 0.5, offsetX = 0, offsetY = 0 }
    pcall(function()
        slot:SetAnchors({ Minimum = { X = at.x, Y = at.y }, Maximum = { X = at.x, Y = at.y } })
        slot:SetAlignment({ X = at.alignX, Y = at.alignY })
        slot:SetPosition({ X = at.offsetX, Y = at.offsetY })
        slot:SetAutoSize(true)
    end)
    -- The root and the canvas let the mouse through; only the button takes clicks.
    pcall(function() hud:SetVisibility(HIT_TEST_INVISIBLE + 1) end) -- SelfHitTestInvisible
    pcall(function() canvas:SetVisibility(HIT_TEST_INVISIBLE + 1) end)
    hud:AddToViewport(VIEWPORT_Z)
    widget, button, wasDown, showing = hud, btn, false, nil
end

local function remove()
    local old = widget
    widget, button, showing = nil, nil, nil
    if old ~= nil then pcall(function() old:RemoveFromParent() end) end
end

--- opts = { label, tip, isOpen = fn, canShow = fn, onClick = fn }
function M.start(opts, theme, setLog)
    if setLog then log = setLog end
    LoopInGameThreadWithDelay(POLL_MS, function()
        if failures >= 3 then return end
        ticks = ticks + 1
        local okTick, err = pcall(function()
            if widget ~= nil and not (valid(widget) and valid(button)) then widget, button, showing = nil, nil, nil end
            -- About once a second: is there a resort, and so should there be a tab at all?
            if widget == nil then
                if ticks % 30 ~= 0 or not opts.canShow() then return end
                local ok, why = pcall(build, opts, theme)
                if not ok then
                    failures = failures + 1
                    log("Screen tab failed (" .. failures .. "/3): " .. tostring(why))
                    remove()
                    return
                end
            elseif ticks % 30 == 0 and not opts.canShow() then
                remove()
                return
            end
            local want = not opts.isOpen()
            if want ~= showing then
                widget:SetVisibility(want and (HIT_TEST_INVISIBLE + 1) or COLLAPSED)
                showing = want
            end
            if not want then
                wasDown = false
                return
            end
            local down = button:IsPressed() == true
            if down and not wasDown then opts.onClick() end
            wasDown = down
        end)
        if not okTick then
            failures = failures + 1
            log("Screen tab stopped a tick (" .. failures .. "/3): " .. tostring(err))
            remove()
        end
    end)
end

return M
