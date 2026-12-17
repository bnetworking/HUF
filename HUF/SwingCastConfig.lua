-- HUF: Data Bars > Swing Timer/Castbar (left: swing timer, right: cast bar).

local _, ns = ...
local UI = ns.UI
local COL_W, COL2_X = 330, 366

local function SW() return ns.db.swingTimer end
local function CB() return ns.db.castBar end

function ns.SwingCastTab(f)
    local sel = "mh"
    local function BAR() return SW().bars[sel] end
    -- getter and setter as two single values
    local function G(t, k) return function() return t()[k] end end
    local function S(t, k) return function(v) t()[k] = v end end

    -------------------------------------------------------------------
    -- left: swing timer
    -------------------------------------------------------------------
    -- examples on screen while this tab is open (unlock mode shows them too,
    -- but there the settings can't be changed)
    local pv = UI.Check(f, COL_W, "Preview the bars", function() return ns.SwingCast.preview end,
        function(v) ns.SwingCast.SetPreview(v) end,
        "Shows the swing bars and an example cast while this tab is open, so you see each change at once. Not saved: off again when you leave the tab.")
    pv:SetPoint("TOPLEFT", 0, 0)
    f:HookScript("OnHide", function() if ns.SwingCast.preview then ns.SwingCast.SetPreview(false) end end)

    local L = UI.Column(f, 0, -26, COL_W)
    L:Header("Swing Timer")
    L:Check("Use HUF Swing Timer", G(SW, "enabled"), S(SW, "enabled"),
        "Bars for your main hand, offhand and ranged swings, counting down to the next one. Replaces the game's own swing timer (turned on again when you switch this off). Move it in unlock mode (/huf unlock).")
    L:Check("Detach the bars", G(SW, "detached"), function(v) ns.SwingCast.SetDetached(v) end,
        "Each bar on its own: move them one by one in unlock mode. Off: stacked under each other.")
    L:Cycle("Bar", { { value = "mh", text = "Main Hand" }, { value = "oh", text = "Offhand" }, { value = "ranged", text = "Ranged" } },
        function() return sel end, function(v) sel = v if ns.RefreshConfig then ns.RefreshConfig() end end,
        "Which bar the settings below change. Each bar has its own.")
    L:Slider("Width", 60, 500, 1, G(BAR, "width"), S(BAR, "width"))
    L:Slider("Height", 4, 40, 1, G(BAR, "height"), S(BAR, "height"))
    L:Slider("Text size", 6, 24, 1, G(BAR, "fontSize"), S(BAR, "fontSize"))
    L:Cycle("Bar texture", ns.TextureChoices, G(BAR, "texture"), S(BAR, "texture"))
    L:Color("Bar colour", G(BAR, "color"), S(BAR, "color"))
    L:Slider("Border size", 0, 4, 1, G(BAR, "border"), S(BAR, "border"))
    L:Color("Border colour", G(BAR, "borderColor"), S(BAR, "borderColor"))
    L:Slider("Space between the bars (stacked)", 0, 20, 1, G(SW, "gap"), S(SW, "gap"))
    L:Note("The bar's name on its left, the time to the next swing on its right. A bar shows while that hand swings.")

    -------------------------------------------------------------------
    -- right: cast bar
    -------------------------------------------------------------------
    local R = UI.Column(f, COL2_X, -26, COL_W)
    R:Header("Cast Bar")
    R:Check("Use HUF cast bar", G(CB, "enabled"), S(CB, "enabled"),
        "Your own casts. Replaces the game's cast bar (it comes back after /reload when you switch this off). Move it in unlock mode (/huf unlock).")
    R:Slider("Width", 60, 500, 1, G(CB, "width"), S(CB, "width"))
    R:Slider("Height", 4, 40, 1, G(CB, "height"), S(CB, "height"))
    R:Slider("Text size", 6, 24, 1, G(CB, "fontSize"), S(CB, "fontSize"))
    R:Cycle("Bar texture", ns.TextureChoices, G(CB, "texture"), S(CB, "texture"))
    R:Color("Bar colour", G(CB, "color"), S(CB, "color"))
    R:Slider("Border size", 0, 4, 1, G(CB, "border"), S(CB, "border"))
    R:Color("Border colour", G(CB, "borderColor"), S(CB, "borderColor"))
    R:Slider("Icon size", 8, 40, 1, G(CB, "iconSize"), S(CB, "iconSize"))
    -- latency: check + its colour on one row
    local lat = R:Check("Show latency in bar", G(CB, "latency"), S(CB, "latency"),
        "The end of the bar in this colour: the time your cast needs to reach the server and come back (your latency). A 2 second cast at 200 ms latency: the last 10%. The spell goes off when the bar reaches that part, so you can start the next cast there.")
    local lhalf = math.floor((R.width - 16) / 2)
    lat:SetWidth(lhalf)
    local lc = UI.Color(f, lhalf, "Latency colour", G(CB, "latencyColor"), S(CB, "latencyColor"))
    lc:ClearAllPoints()
    lc:SetPoint("LEFT", lat, "LEFT", lhalf + 16, 0)
    -- each part: shown or not + where (Top = above, Middle = inside, Bottom = below)
    local half = math.floor((R.width - 16) / 2)
    local function Part(key, text, tip)
        local O = function() return CB()[key] end
        local chk = R:Check(text, G(O, "show"), S(O, "show"), tip)
        chk:SetWidth(half)
        local dd = UI.Dropdown(f, half, "", ns.SwingCast.POSITIONS, G(O, "pos"), S(O, "pos"),
            "Top = above the bar, Middle = inside it (\"outside\": beside it), Bottom = below it.")
        dd:ClearAllPoints()
        dd:SetPoint("LEFT", chk, "LEFT", half + 16, 0)
    end
    Part("icon", "Show spell icon")
    Part("name", "Show spell name")
    Part("time", "Show remaining cast duration", "In seconds with one decimal (2.4).")
    Part("target", "Show spell target", "The unit you cast on, named as HUF names it (privacy setting). Left out when HUF can't tell who it is.")
end
