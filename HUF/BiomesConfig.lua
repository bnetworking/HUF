-- HUF: biome settings (GENERAL > Utility Frames > Biomes).

local _, ns = ...
local UI = ns.UI
local COL_W, COL2_X = 330, 366

local function B() return ns.db.biomes end
-- getter and setter as two single values (a pair cut short by a following
-- argument loses its setter)
local function G(k) return function() return B()[k] end end
local function S(k) return function(v) B()[k] = v if ns.Biomes then ns.Biomes.Update() end end end

ns.RegisterPage("biomes", "Biomes", "utility", function(page)
    local L = UI.Column(page, 0, 0, COL_W)
    L:Header("Biomes").hufNoGate = true
    local master = L:Check("Show the biome window", G("enabled"), S("enabled"),
        "A small window with the biomes of the place you are in (Forest, Snowy, Strongholds and Cities ...) and your equipped gear whose bonus depends on a biome: in its quality colour while the bonus is on here, greyed out while it isn't. Hover an item for its tooltip, click to open it, Shift + click to link it. Move the window in unlock mode.")
    master.hufNoGate = true
    UI.Gate(page, master, function() return B().enabled end)
    L:Check("Show gear whose bonus is off here", G("showInactive"), S("showInactive"),
        "Greyed out under the active ones. Off: only the gear whose biome bonus is on right now.")
    L:Note("WoW: Forever has no \"which biome am I in\" for addons: HUF matches the zone and sub-zone against the biome lists from the game files (build 1.60.1, via BiomeBadge / wowsims). The gear is read from the item tooltips (English wording).")
    L:Note("A data bar block \"Biome\" shows the biomes too (Data Bars > Blocks).")

    local R = UI.Column(page, COL2_X, 0, COL_W)
    R:Header("Look")
    R:Cycle("Font", function() return ns.FontChoices(true) end, G("font"), S("font"))
    R:Slider("Font size", 8, 20, 1, G("fontSize"), S("fontSize"))
    R:Cycle("Outline", ns.OUTLINES_G, G("outline"), S("outline"))
    R:Slider("Background opacity", 0, 1, 0.05, G("bgAlpha"), S("bgAlpha"), "%.2f")
    R:Slider("Scale", 0.5, 2, 0.05, G("scale"), S("scale"), "%.2f")
end)
