-- HUF: swing timer and player cast bar (Data Bars > Swing Timer/Castbar).
-- Swing timer: WoW: Forever's PLAYER_SWING (swingDuration, swingType) starts a
-- bar per hand (main hand, off hand, ranged); the game's own swing bars are
-- turned off through its showSwingTimer setting while HUF's are on.
-- Cast bar: HUF's cast bar engine (Cast.lua) on the player, with the spell
-- icon, name, time left and target placed around or inside the bar; the
-- game's player cast bar is parked (back after /reload when turned off).

local _, ns = ...
local SC = {}
ns.SwingCast = SC

local FLAT = "Interface\\Buttons\\WHITE8X8"
local function IsSecret(v) return ns.IsSecret(v) end

SC.HANDS = { "mh", "oh", "ranged" }
SC.LABEL = { mh = "Main Hand", oh = "Offhand", ranged = "Ranged" }

-- positions of a cast bar text / the icon: "Top" = above the bar (outside),
-- "Middle" = inside, "Bottom" = below (outside); OUTLEFT / OUTRIGHT = beside it
SC.POSITIONS = {
    { value = "TOPLEFT", text = "Top left" }, { value = "TOP", text = "Top center" }, { value = "TOPRIGHT", text = "Top right" },
    { value = "LEFT", text = "Middle left" }, { value = "CENTER", text = "Middle center" }, { value = "RIGHT", text = "Middle right" },
    { value = "OUTLEFT", text = "Middle left, outside" }, { value = "OUTRIGHT", text = "Middle right, outside" },
    { value = "BOTTOMLEFT", text = "Bottom left" }, { value = "BOTTOM", text = "Bottom center" }, { value = "BOTTOMRIGHT", text = "Bottom right" },
}
-- element point, bar point, x, y (gap: outside), inside texts keep 4 px off the edge
local PLACE = {
    TOPLEFT = { "BOTTOMLEFT", "TOPLEFT", 0, 1 }, TOP = { "BOTTOM", "TOP", 0, 1 }, TOPRIGHT = { "BOTTOMRIGHT", "TOPRIGHT", 0, 1 },
    LEFT = { "LEFT", "LEFT", 4, 0 }, CENTER = { "CENTER", "CENTER", 0, 0 }, RIGHT = { "RIGHT", "RIGHT", -4, 0 },
    OUTLEFT = { "RIGHT", "LEFT", -4, 0 }, OUTRIGHT = { "LEFT", "RIGHT", 4, 0 },
    BOTTOMLEFT = { "TOPLEFT", "BOTTOMLEFT", 0, -1 }, BOTTOM = { "TOP", "BOTTOM", 0, -1 }, BOTTOMRIGHT = { "TOPRIGHT", "BOTTOMRIGHT", 0, -1 },
}
local RIGHTSIDE = { TOPRIGHT = true, RIGHT = true, BOTTOMRIGHT = true, OUTLEFT = true }

---------------------------------------------------------------------------
-- a bar with a border of its own size and colour
---------------------------------------------------------------------------
local function NewBar(parent)
    local h = CreateFrame("Frame", nil, parent)
    h.edge = h:CreateTexture(nil, "BACKGROUND", nil, -8)
    h.edge:SetAllPoints()
    h.edge:SetTexture(FLAT)
    h.bg = h:CreateTexture(nil, "BACKGROUND", nil, -7)
    h.bg:SetTexture(FLAT)
    h.bg:SetVertexColor(0.06, 0.06, 0.07, 0.85)
    h.bar = CreateFrame("StatusBar", nil, h)
    h.bar:SetMinMaxValues(0, 1)
    h.bar:SetValue(0)
    h.over = CreateFrame("Frame", nil, h)        -- texts above the fill
    h.over:SetAllPoints()
    h.over:SetFrameLevel(h.bar:GetFrameLevel() + 3)
    return h
end

local function C3(c, r, g, b) c = c or {} return c.r or r, c.g or g, c.b or b end

local function StyleBar(h, c, w, ht)
    local b = math.max(0, c.border or 1)
    h:SetSize(w + 2 * b, ht + 2 * b)
    h.edge:SetShown(b > 0)
    h.edge:SetVertexColor(C3(c.borderColor, 0, 0, 0))
    for _, t in ipairs({ h.bg, h.bar }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", b, -b)
        t:SetPoint("BOTTOMRIGHT", -b, b)
    end
    h.bar:SetStatusBarTexture(ns.TexturePath(c.texture))
    h.bar:SetStatusBarColor(C3(c.color, 1, 0.7, 0.2))
end

local function Font(fs, size, s)
    ns.ApplyFont(fs, s.font or "GLOBAL", size or 11, s.outline or "GLOBAL")
end

---------------------------------------------------------------------------
-- Swing timer
---------------------------------------------------------------------------
local swing, swingBars = nil, {}
-- examples on screen: unlock mode, or the settings tab's "Preview the bars"
local function Previewing() return ns.unlocked or SC.preview end
local timers = { mh = {}, oh = {}, ranged = {} }      -- endT, dur per hand
local function SW() return ns.db.swingTimer end

local function HandOf(t)
    local function ByName(s)
        s = s:lower()
        if s:find("off") then return "oh" end
        if s:find("rang") then return "ranged" end
        return "mh"
    end
    if type(t) == "string" and not IsSecret(t) then return ByName(t) end
    local E = Enum and Enum.PlayerSwingType
    if type(t) == "number" and not IsSecret(t) then
        if E then for k, v in pairs(E) do if v == t then return ByName(k) end end end
        if t == 1 then return "oh" elseif t == 2 then return "ranged" end
    end
    return "mh"
end

-- the shown bars under each other from the block's top
local function LayoutSwing()
    if not swing then return end
    local s = SW()
    local y, wMax, any = 0, 1, false
    local preview = Previewing() and s.enabled
    for _, k in ipairs(SC.HANDS) do
        local h = swingBars[k]
        local c = s.bars[k]
        StyleBar(h, c, c.width, c.height)
        Font(h.label, c.fontSize, s)
        Font(h.time, c.fontSize, s)
        local on = s.enabled and (preview or (timers[k].endT ~= nil))
        h:ClearAllPoints()
        if s.detached then
            -- each bar at its own place
            h:SetParent(UIParent)
            h:SetFrameStrata("MEDIUM")
            local p = c.point
            h:SetPoint(p[1], UIParent, p[2], p[3] or 0, p[4] or 0)
        else
            h:SetParent(swing)
            if on then
                h:SetPoint("TOP", swing, "TOP", 0, -y)
                y = y + h:GetHeight() + (s.gap or 3)
                wMax = math.max(wMax, h:GetWidth())
                any = true
            end
        end
        h:SetShown(on)
        if preview and not timers[k].endT then
            local sample = { mh = 0.65, oh = 0.3, ranged = 0.85 }
            h.bar:SetValue(sample[k])
            h.time:SetText(({ mh = "1.2", oh = "2.4", ranged = "0.4" })[k])
        end
    end
    swing:SetSize(wMax, math.max(1, y - (s.gap or 3)))
    swing:SetShown(s.enabled and any and not s.detached)
end
SC.LayoutSwing = LayoutSwing

local function SwingUpdate()
    local now = GetTime()
    local changed = false
    for _, k in ipairs(SC.HANDS) do
        local t = timers[k]
        if t.endT then
            local left = t.endT - now
            local h = swingBars[k]
            if left < -0.5 then
                t.endT, t.dur = nil, nil
                changed = true
            else
                h.bar:SetValue(1 - math.max(0, left) / math.max(0.01, t.dur))
                h.time:SetFormattedText("%.1f", math.max(0, left))
            end
        end
    end
    if changed then LayoutSwing() end
end

-- the game's swing bars off while HUF's are on (and back on when HUF turned them off)
local function NativeSwing(hufOn)
    if not (C_CVar and C_CVar.GetCVar) then return end
    ns.RunOOC("swingcvar", function()
        local cur = C_CVar.GetCVar("showSwingTimer")
        if cur == nil then return end
        if hufOn and cur ~= "0" then
            HUFDB.swingCVarWas = cur
            pcall(C_CVar.SetCVar, "showSwingTimer", "0")
            ns.Log("swing", "the game's swing timer off (was %s)", tostring(cur))
        elseif not hufOn and HUFDB.swingCVarWas then
            pcall(C_CVar.SetCVar, "showSwingTimer", HUFDB.swingCVarWas)
            ns.Log("swing", "the game's swing timer back (%s)", tostring(HUFDB.swingCVarWas))
            HUFDB.swingCVarWas = nil
        end
    end)
end

local function MakeSwing()
    if swing then return end
    swing = CreateFrame("Frame", "HUF_SwingTimer", UIParent)
    swing:SetFrameStrata("MEDIUM")
    for _, k in ipairs(SC.HANDS) do
        local h = NewBar(swing)
        h.label = h.over:CreateFontString(nil, "OVERLAY")
        h.label:SetPoint("LEFT", 4, 0)
        h.time = h.over:CreateFontString(nil, "OVERLAY")
        h.time:SetPoint("RIGHT", -4, 0)
        Font(h.label, SW().bars[k].fontSize, SW())      -- a font before any text
        Font(h.time, SW().bars[k].fontSize, SW())
        h.label:SetText(SC.LABEL[k])
        swingBars[k] = h
    end
    swing:SetScript("OnUpdate", SwingUpdate)
    swing:SetScript("OnEvent", function(_, event, dur, kind)
        if event == "PLAYER_SWING" then
            if IsSecret(dur) or type(dur) ~= "number" or dur <= 0 then return end
            local k = HandOf(kind)
            timers[k].dur = dur
            timers[k].endT = GetTime() + dur
            LayoutSwing()
        elseif event == "PLAYER_DEAD" then
            for _, t in pairs(timers) do t.endT, t.dur = nil, nil end
            LayoutSwing()
        end
    end)
end

function SC.ApplySwing()
    local s = SW()
    if not s.enabled and not swing then
        if HUFDB and HUFDB.swingCVarWas then NativeSwing(false) end    -- turned off in an earlier session
        return
    end
    MakeSwing()
    local p = s.point
    swing:ClearAllPoints()
    swing:SetPoint(p[1], UIParent, p[2], p[3] or 0, p[4] or 0)
    if s.enabled then
        pcall(swing.RegisterEvent, swing, "PLAYER_SWING")
        swing:RegisterEvent("PLAYER_DEAD")
    else
        swing:UnregisterAllEvents()
        for _, t in pairs(timers) do t.endT, t.dur = nil, nil end
    end
    NativeSwing(s.enabled)
    LayoutSwing()
end
function SC.SwingFrame() return swing end
function SC.SwingBar(k) return swingBars[k] end

-- detach: every bar keeps the place it has now (in the stack) as its own
function SC.SetDetached(v)
    local s = SW()
    if v and not s.detached and swing then
        local was = SC.preview
        SC.preview = true
        LayoutSwing()
        for _, k in ipairs(SC.HANDS) do
            local h = swingBars[k]
            local l, b = h:GetLeft(), h:GetBottom()
            if l and b then s.bars[k].point = { "BOTTOMLEFT", "BOTTOMLEFT", math.floor(l + 0.5), math.floor(b + 0.5) } end
        end
        SC.preview = was
    end
    s.detached = v and true or false
    LayoutSwing()
end

---------------------------------------------------------------------------
-- Cast bar
---------------------------------------------------------------------------
local cast
local function CB() return ns.db.castBar end

local CANDIDATES = { "target", "mouseover", "focus", "player", "pet", "targettarget" }
for i = 1, 4 do CANDIDATES[#CANDIDATES + 1] = "party" .. i; CANDIDATES[#CANDIDATES + 1] = "partypet" .. i end
for i = 1, 40 do CANDIDATES[#CANDIDATES + 1] = "raid" .. i end

-- the spell target's name as HUF shows names (privacy); nil when it can't
-- be matched to a unit (then no name at all, never a real one by mistake)
local function TargetText(name)
    if type(name) ~= "string" or IsSecret(name) or name == "" then return nil end
    for _, u in ipairs(CANDIDATES) do
        if UnitExists(u) then
            local first, last = UnitName(u)
            if not IsSecret(first) and first then
                local full = (type(last) == "string" and not IsSecret(last) and last ~= "") and (first .. " " .. last) or first
                if name == first or name == full then
                    local ok, shown = pcall(ns.NameText, u, "PRIVACY")
                    if ok and type(shown) == "string" and shown ~= "" then return shown end
                end
            end
        end
    end
    return nil
end

local function PlaceAll()
    local c = CB()
    local h = cast
    local isz = c.iconSize or 18
    -- the icon first: a text at the same place goes beside it
    local function Put(el, key, shift)
        local o = c[key]
        el:ClearAllPoints()
        local p = PLACE[o.pos] or PLACE.CENTER
        local x = p[3] + (shift or 0) * (RIGHTSIDE[o.pos] and -1 or 1)
        el:SetPoint(p[1], h, p[2], x, p[4])
        if el.SetJustifyH then
            el:SetJustifyH(RIGHTSIDE[o.pos] and "RIGHT" or ((o.pos == "TOP" or o.pos == "CENTER" or o.pos == "BOTTOM") and "CENTER" or "LEFT"))
        end
    end
    h.icon:SetSize(isz, isz)
    Put(h.icon, "icon")
    local function Shift(key)
        if c.icon.show and c[key].pos == c.icon.pos then return isz + 4 end
        return 0
    end
    -- names and targets stay inside the bar's width (a long one is cut)
    h.name:SetWidth(math.max(20, c.width - Shift("name") - 30))
    h.target:SetWidth(math.max(20, c.width - Shift("target")))
    Put(h.name, "name", Shift("name"))
    Put(h.time, "time", Shift("time"))
    Put(h.target, "target", Shift("target"))
end

local function ShowParts(active)
    local c = CB()
    cast.icon:SetShown(active and c.icon.show)
    cast.name:SetShown(active and c.name.show)
    cast.time:SetShown(active and c.time.show)
    cast.target:SetShown(active and c.target.show and (cast.target:GetText() or "") ~= "")
end

local function CastUpdate(self)
    if not cast.endT then cast.time:SetText("") return end
    local left = cast.endT - GetTime()
    cast.time:SetFormattedText("%.1f", math.max(0, left))
end

local function CastTimes()
    local _, _, _, s, e = UnitCastingInfo("player")
    if type(s) == "nil" then _, _, _, s, e = UnitChannelInfo("player") end
    if type(e) == "number" and not IsSecret(e) then cast.endT = e / 1000 else cast.endT = nil end
    cast.durMS = (type(s) == "number" and type(e) == "number" and not IsSecret(s) and not IsSecret(e)) and (e - s) or nil
end

-- latency: the part of the bar the cast spends on its way to the server and
-- back (world latency / cast time): at the end of a cast, at the start of a
-- channel (it drains towards the left)
local function ShowLatency(share)
    local c = CB()
    local t = cast.lat
    if not (c.latency and share and share > 0) then t:Hide() return end
    local w = cast.bar:GetWidth()
    if not w or w <= 0 then t:Hide() return end
    t:ClearAllPoints()
    if cast.bar.channel then
        t:SetPoint("TOPLEFT", cast.bar, "TOPLEFT")
        t:SetPoint("BOTTOMLEFT", cast.bar, "BOTTOMLEFT")
    else
        t:SetPoint("TOPRIGHT", cast.bar, "TOPRIGHT")
        t:SetPoint("BOTTOMRIGHT", cast.bar, "BOTTOMRIGHT")
    end
    t:SetWidth(math.max(1, w * math.min(1, share)))
    local col = c.latencyColor or { r = 0.3, g = 0.55, b = 1 }
    t:SetVertexColor(col.r, col.g, col.b, 0.65)
    t:Show()
end

local function LatencyShare()
    if not cast.durMS or cast.durMS <= 0 then return nil end
    local _, _, home, world = GetNetStats()
    local ms = (type(world) == "number" and world > 0) and world or home
    if type(ms) ~= "number" or ms <= 0 then return nil end
    return ms / cast.durMS
end

local sentTarget, sentAt
local function MakeCast()
    if cast then return end
    cast = NewBar(UIParent)
    cast:SetFrameStrata("MEDIUM")
    cast:Hide()
    local c = cast.bar
    ns.Cast.Decorate(c)
    cast.lat = c:CreateTexture(nil, "ARTWORK", nil, 2)      -- above the fill, under the "Interrupted!" wash
    cast.lat:SetTexture(FLAT)
    cast.lat:Hide()
    c.showInterrupt = true
    c.icon = cast.over:CreateTexture(nil, "OVERLAY")
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cast.icon = c.icon
    cast.name = cast.over:CreateFontString(nil, "OVERLAY")
    cast.name:SetWordWrap(false)
    c.text = cast.name
    cast.time = cast.over:CreateFontString(nil, "OVERLAY")
    cast.target = cast.over:CreateFontString(nil, "OVERLAY")
    for _, fs in ipairs({ cast.name, cast.time, cast.target }) do Font(fs, CB().fontSize, CB()) end
    cast.target:SetWordWrap(false)
    c.OnCastShow = function()
        CastTimes()
        ShowLatency(not c.interrupted and LatencyShare() or nil)
        if not c.interrupted then
            local fresh = sentAt and (GetTime() - sentAt) < 1.5
            cast.target:SetText(fresh and TargetText(sentTarget) or "")
        end
        cast:Show()
        ShowParts(true)
        if c.interrupted then cast.time:Hide() cast.target:Hide() end
    end
    c.OnCastHide = function()
        cast.endT = nil
        cast.lat:Hide()
        if not Previewing() then cast:Hide() end
    end
    cast:SetScript("OnUpdate", CastUpdate)
    cast:SetScript("OnEvent", function(_, event, unit, a2, a3, a4)
        if event == "UNIT_SPELLCAST_SENT" then
            sentTarget, sentAt = a2, GetTime()
            return
        end
        -- (unit, castGUID, spellID, interruptedBy)
        ns.Cast.OnEvent(c, "player", event, a2, a3, a4, 1)
    end)
end

-- unlock mode: an example cast to place it
local function PreviewCast(on)
    if not cast then return end
    local c = cast.bar
    if on then
        c.startMS = nil
        c:SetScript("OnUpdate", nil)
        c:SetMinMaxValues(0, 1)
        c:SetValue(0.6)
        c:Show()
        cast.icon:SetTexture(136048)       -- a spell icon (Frostbolt-like)
        cast.name:SetText("Spell name")
        cast.target:SetText(ns.NameText("player", "PRIVACY") or "Target")
        cast.endT = GetTime() + 1.3
        cast.previewing = true
        c.channel = false
        ShowLatency(0.1)
        cast:Show()
        ShowParts(true)
    elseif cast.previewing then
        cast.previewing = nil
        cast.endT = nil
        ns.Cast.Stop(c, true)
        cast:Hide()
    end
end

function SC.ApplyCast()
    local c = CB()
    if not c.enabled and not cast then return end
    MakeCast()
    StyleBar(cast, c, c.width, c.height)
    cast.bar.color = { r = c.color.r, g = c.color.g, b = c.color.b }
    for _, fs in ipairs({ cast.name, cast.time, cast.target }) do Font(fs, c.fontSize, c) end
    local p = c.point
    cast:ClearAllPoints()
    cast:SetPoint(p[1], UIParent, p[2], p[3] or 0, p[4] or 0)
    PlaceAll()
    cast:UnregisterAllEvents()
    if c.enabled then
        for _, e in ipairs(ns.Cast.EVENTS) do cast:RegisterUnitEvent(e, "player") end
        cast:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
        if ns.Units and ns.Units.Kill then
            ns.Units.Kill("PlayerCastingBarFrame")
            ns.Units.Kill("CastingBarFrame")
        end
        PreviewCast(Previewing())
        if not Previewing() then ns.Cast.Start(cast.bar, "player") end
    else
        PreviewCast(false)
        ns.Cast.Stop(cast.bar, true)
        cast:Hide()
    end
end
function SC.CastFrame() return cast end

-- unlock mode on / off: the examples
function SC.Preview()
    if swing then LayoutSwing() end
    if cast and CB().enabled then
        PreviewCast(Previewing())
        if not Previewing() then ns.Cast.Start(cast.bar, "player") end
    end
end

-- the settings tab's preview (not saved; off when the tab closes)
function SC.SetPreview(v)
    SC.preview = v and true or false
    if v then SC.Apply() end
    SC.Preview()
end

function SC.Apply()
    if not ns.db then return end
    SC.ApplySwing()
    SC.ApplyCast()
end

function SC.Report(add)
    local s, c = SW(), CB()
    local cv = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("showSwingTimer")
    add(("swing timer: enabled=%s game cvar=%s (was %s) bars mh=%s oh=%s ranged=%s | cast bar: enabled=%s icon=%s/%s name=%s/%s time=%s/%s target=%s/%s"):format(
        tostring(s.enabled), tostring(cv), tostring(HUFDB and HUFDB.swingCVarWas),
        tostring(timers.mh.endT ~= nil), tostring(timers.oh.endT ~= nil), tostring(timers.ranged.endT ~= nil),
        tostring(c.enabled), tostring(c.icon.show), tostring(c.icon.pos), tostring(c.name.show), tostring(c.name.pos),
        tostring(c.time.show), tostring(c.time.pos), tostring(c.target.show), tostring(c.target.pos)))
end

ns.OnRefresh(function() if HUFDB and ns.db then SC.Apply() end end)
ns.On("PLAYER_LOGIN", function() C_Timer.After(1, function() if ns.db then SC.Apply() end end) end)
