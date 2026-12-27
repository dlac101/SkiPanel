-- The panel's look, taken from the game: the main menu's trail-sign colours (green, blue, slate, brown, crimson)
-- on a dark slate board, the game's display font (Caprasimo) for headings and its text font for everything else.
--
-- Fonts: the game loads its fonts natively (no UFont asset to point at), so the panel borrows them: it finds a
-- text block of the game's own HUD that uses the font and copies that block's font settings onto each of its
-- own texts (a struct copy, which carries the native font along). No donor found = the engine's default font.
local M = {}

-- Sizes in Slate units (they scale with the game's UI scale).
M.WIDTH = 470
M.EDGE = 56 -- gap to the right screen edge: the game's column of map-overlay icons
M.TOP = 96 -- below the game's top bar
M.BOTTOM = 24
M.SWITCH_WIDTH = 58
M.STEP_WIDTH = 90
M.STEP_VALUE_WIDTH = 66

--- Text size: 1 is normal; 0.6 to 1.6 (the panel's Smaller / Larger buttons, or config panel_text_size). Fonts,
--- the drawer width and the fixed button widths change together so nothing clips. Below 1 the widths shrink
--- less than the text (60% text = 72% width): button padding and borders do not shrink, and at a straight 60%
--- "Pay off loans" and "Almost there" hung out of their buttons. Always computed from the normal sizes, so
--- stepping up and down does not pile up rounding. Call before init() and before the sections are (re)built.
M.SCALE = 1
local BASE = { WIDTH = 470, SWITCH_WIDTH = 58, STEP_WIDTH = 90, STEP_VALUE_WIDTH = 66, TAB_FONT = 13,
    FONTS = { fontTitle = 20, fontSection = 17, fontItem = 15, fontHint = 13, fontDropdown = 15 } }
function M.setScale(n)
    n = tonumber(n) or 1
    if n ~= n then n = 1 end
    n = math.max(0.6, math.min(1.6, n))
    M.SCALE = n
    local w = n < 1 and (0.3 + 0.7 * n) or n
    M.WIDTH_SCALE = w
    for _, key in ipairs({ "WIDTH", "SWITCH_WIDTH", "STEP_WIDTH", "STEP_VALUE_WIDTH" }) do
        M[key] = math.floor(BASE[key] * w + 0.5)
    end
    for key, v in pairs(BASE.FONTS) do M.FONTS[key] = math.floor(v * n + 0.5) end
    M.TAB_FONT = math.floor(BASE.TAB_FONT * n + 0.5)
    return n
end
M.WIDTH_SCALE = 1
M.FONTS = { fontTitle = 20, fontSection = 17, fontItem = 15, fontHint = 13, fontDropdown = 15 }

local function channel(v)
    v = v / 255
    return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end
--- "#3C8A4E" (as seen on screen) -> the linear colour Unreal wants.
local function hex(code, alpha)
    local r, g, b = code:match("^#?(%x%x)(%x%x)(%x%x)$")
    return { R = channel(tonumber(r, 16)), G = channel(tonumber(g, 16)), B = channel(tonumber(b, 16)), A = alpha or 1 }
end
M.hex = hex

M.PALETTE = {
    board = "#1F2A33", -- the panel
    boardEdge = "#0F161C",
    plank = "#47535C", -- the menu's slate rows: ordinary buttons
    plankText = "#FFFFFF",
    green = "#3C8A4E", -- "New Game": switched on, good news
    blue = "#28536F", -- "Load Game": the active tab, values
    brown = "#6B4528",
    red = "#8E2033", -- "Exit Game": danger
    snow = "#F4F7F9", -- text
    frost = "#B9C6CF", -- quiet text
    sky = "#8FD0F0", -- live values
    sun = "#F2C14E", -- section titles
    off = "#2C3740", -- a switch that is off
    offText = "#9AA8B2",
}

function M.colors()
    local p = M.PALETTE
    return {
        panelBg = hex(p.board, 0.96),
        panelBorder = hex(p.boardEdge, 0.96),
        textPrimary = hex(p.snow),
        textMuted = hex(p.frost),
        textAccent = hex(p.sky),
        textStatus = hex(p.sun),
        titleText = hex(p.snow),
        hintText = hex(p.frost),
        buttonBg = hex(p.plank),
        buttonText = hex(p.plankText),
        buttonBgPrimary = hex(p.blue),
        buttonTextPrimary = hex(p.snow),
        buttonBgSecondary = hex(p.off),
        buttonTextSecondary = hex(p.offText),
        buttonBgSuccess = hex(p.green),
        buttonTextSuccess = hex(p.snow),
        buttonBgDanger = hex(p.red),
        buttonTextDanger = hex(p.snow),
        buttonBgWarning = hex(p.brown),
        buttonTextWarning = hex(p.snow),
        buttonBgActive = hex(p.green),
        buttonTextActive = hex(p.snow),
        buttonBgDisabled = hex(p.off),
        buttonTextDisabled = hex(p.offText),
        sectionHeaderBg = hex(p.board, 0),
        sectionMark = hex(p.sun),
        sectionAccent = hex(p.sun),
        sectionTitle = hex(p.sun),
        sectionTitleOpen = hex(p.sun),
        sectionRule = hex(p.plank),
        guideLine = hex(p.board, 0),
        pinnedBg = hex(p.boardEdge, 0.6),
        pinnedLine = hex(p.plank),
        overlayDim = hex("#000000", 0.6),
        confirmCardBg = hex(p.board, 0.98),
        confirmDivider = hex(p.plank),
        linkBg = hex("#000000", 0),
        linkText = hex(p.frost),
    }
end

function M.tones()
    local p = M.PALETTE
    return { value = hex(p.sky), good = hex(p.snow), bad = hex("#FF9C8A"), muted = hex(p.frost) }
end

------------------------------------------------------------------------------------------------
-- Fonts borrowed from the game's HUD
------------------------------------------------------------------------------------------------
-- Where to look for a text block that uses each font: { widget class, property holding a TextBlock }. The first
-- one that exists wins. Filled in from the live game (see docs/NOTES.md "Panel").
M.FONT_DONORS = {
    -- LEFT EMPTY ON PURPOSE (2026-12-26). With { "TopStatusBarWidget", "DateText" } here the panel did draw in
    -- the game's Lexend, but it stopped updating and the game crashed about a minute later with an access
    -- violation inside Slate's paint pass. Do not fill this in again. A second route (copying Roboto's CompositeFont
    -- into a new Font and pointing it at Lexend-Regular.ttf) crashed too: see docs/HANDOFF.md before trying more.
    heading = {},
    body = {},
}
local donors = {}

local function valid(o)
    local ok, r = pcall(function() return o ~= nil and o:IsValid() end)
    return ok and r == true
end

local function findDonor(kind)
    local d = donors[kind]
    if d ~= nil and valid(d) then return d end
    donors[kind] = nil
    for _, where in ipairs(M.FONT_DONORS[kind] or {}) do
        local ok, block = pcall(function()
            local w = FindFirstOf(where[1])
            if not valid(w) then return nil end
            local b = w[where[2]]
            return valid(b) and b or nil
        end)
        if ok and block ~= nil then
            donors[kind] = block
            return block
        end
    end
    return nil
end

--- The font settings to copy for a text of this size, or nil. Called by the menu library for every text it builds.
function M.fontFor(size)
    local block = findDonor(size >= M.FONTS.fontSection and "heading" or "body")
    if block == nil then return nil end
    return block.Font
end

------------------------------------------------------------------------------------------------
-- Init options for the menu library
------------------------------------------------------------------------------------------------
function M.init(ModMenu, log)
    local Umg = require("MLHub.vendor.ModMenu.core.umg")
    if Umg.SetFontDonor then Umg.SetFontDonor(M.fontFor) end
    local opts = {
        theme = "dark",
        colors = M.colors(),
        toneColors = M.tones(),
        fontScale = 1,
        widthPx = M.WIDTH,
        edgePx = M.EDGE,
        topFrac = 0,
        bottomFrac = 0,
        topPx = M.TOP,
        bottomPx = M.BOTTOM,
        padPanel = { Left = 14, Top = 10, Right = 14, Bottom = 10 },
        pinnedPad = { Left = 0, Top = 4, Right = 0, Bottom = 4 },
        padScale = 0.75,
        buttonPad = { Left = 6, Top = 5, Right = 6, Bottom = 5 },
        headPad = 6,
        betweenPad = 14,
        closeLink = true,
        groupStyle = "label",
        groupMetrics = { indent = 0, guideX = 0, tracking = 60, above = 12, aboveFirst = 4, underHeader = 6, rowGap = 4 },
        tabMetrics = { textHeight = math.floor(32 * M.SCALE + 0.5), minWidth = math.floor(104 * M.WIDTH_SCALE + 0.5), padSide = 12, underline = 3,
            close = math.floor(26 * M.SCALE + 0.5), tabGap = 4 },
        tabTint = { normal = hex(M.PALETTE.frost), active = hex(M.PALETTE.snow) },
    }
    for k, v in pairs(M.FONTS) do opts[k] = v end
    return opts
end

--- Removes panel widgets a previous SkiPanel run left in the viewport (a reload builds a new Lua state, but the
--- old widgets stay on screen and nothing polls them any more).
function M.cleanup(log)
    local removed = 0
    pcall(function()
        for _, w in ipairs(FindAllOf("UserWidget") or {}) do
            pcall(function()
                local name = w:GetFullName()
                if name:find("ModMenu_Root_SkiPanel", 1, true) or name:find("SkiPanelTab_", 1, true) then
                    w:RemoveFromParent()
                    removed = removed + 1
                end
            end)
        end
    end)
    if removed > 0 and log then log("Removed " .. removed .. " panel widget(s) from before the reload.") end
end

return M
