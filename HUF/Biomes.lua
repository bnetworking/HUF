-- HUF: WoW: Forever's biomes (Utility Frames > Biomes, and a data bar block).
-- The game has no "which biome am I in" function: every biome is a fixed list of
-- places (BiomeData.lua). The zone, sub-zone and minimap names are matched against
-- it in the client's own language (C_Map.GetAreaInfo), the way BiomeBadge does;
-- a sub-zone also counts as its parent zone.
-- The gear: equipped items whose tooltip has a line "... in <biome> areas" (read
-- with C_TooltipInfo, English tooltip wording), with a short form of the effect.
-- ns.db.biomes = { enabled, point, scale, font, fontSize, outline, bgAlpha, showInactive }

local _, ns = ...
local UI = ns.UI

local BI = {}
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
ns.Biomes = BI

-- id -> names, colour, the tooltip wording that names it (lower case, longest first)
BI.TYPES = {
    [1]  = { short = "Forest",    full = "Forest and Grassland",     color = "66cc4d", words = { "forest and grassland", "forest" } },
    [2]  = { short = "Mountain",  full = "Mountainous",              color = "b39a80", words = { "mountainous" } },
    [3]  = { short = "Snow",      full = "Snowy",                    color = "cce6ff", words = { "snowy", "snow" } },
    [4]  = { short = "Desert",    full = "Desert",                   color = "e6c266", words = { "desert" } },
    [5]  = { short = "Swamp",     full = "Marsh and Swamp",          color = "6b9966", words = { "marsh and swamp", "swamp", "marsh" } },
    [6]  = { short = "Wasteland", full = "Wasteland",                color = "b38059", words = { "wasteland" } },
    [7]  = { short = "Haunted",   full = "Haunted",                  color = "a680e6", words = { "haunted" } },
    [8]  = { short = "Cavern",    full = "Cavernous or Underground", color = "8c8c99", words = { "cavernous or underground", "underground", "cavernous" } },
    [9]  = { short = "Volcanic",  full = "Volcanic",                 color = "ff6633", words = { "volcanic" } },
    [10] = { short = "City",      full = "Strongholds and Cities",   color = "e6e6e6", words = { "strongholds and cities", "strongholds", "cities" } },
}

local function C() return ns.db and ns.db.biomes end
local function Plain(v) return v ~= nil and not ns.IsSecret(v) end
local function Text(fn)
    if type(fn) ~= "function" then return nil end
    local ok, t = pcall(fn)
    if ok and Plain(t) and type(t) == "string" and t ~= "" then return t end
end

---------------------------------------------------------------------------
-- Where am I: the set of biome ids
---------------------------------------------------------------------------
local index
local function BuildIndex()
    index = { inst = {}, world = {} }
    local info = C_Map and C_Map.GetAreaInfo
    for id, row in pairs(ns.BIOME_AREAS or {}) do
        local bucket = row[3] and index.inst or index.world
        local names = { row[4] }
        if info then
            local ok, n = pcall(info, id)
            if ok and Plain(n) and type(n) == "string" and n ~= "" and n ~= row[4] then names[#names + 1] = n end
        end
        for _, name in ipairs(names) do
            bucket[name] = bucket[name] or {}
            table.insert(bucket[name], id)
        end
    end
end

local function AddTypes(id, set, depth)
    local row = ns.BIOME_AREAS[id]
    if not row or depth > 6 then return end
    for _, t in ipairs(row[1]) do set[t] = true end
    if row[2] and row[2] ~= 0 then AddTypes(row[2], set, depth + 1) end
end

local current = {}       -- [type] = true
local where = ""
function BI.Detect()
    if not index then BuildIndex() end
    local zone = Text(GetRealZoneText) or Text(GetZoneText)
    local sub, mini = Text(GetSubZoneText), Text(GetMinimapZoneText)
    local ok, inside = pcall(IsInInstance)
    inside = ok and Plain(inside) and inside or false
    local first, second = index.world, index.inst
    if inside then first, second = index.inst, index.world end
    local set, seen = {}, {}
    for _, name in ipairs({ sub or "", mini or "", zone or "" }) do
        if name ~= "" and not seen[name] then
            seen[name] = true
            for _, id in ipairs(first[name] or second[name] or {}) do AddTypes(id, set, 0) end
        end
    end
    current = set
    where = sub or zone or ""
    return set
end

function BI.Current() return current end
function BI.Where() return where end
function BI.List(set)
    local list = {}
    for t in pairs(set or current) do if BI.TYPES[t] then list[#list + 1] = t end end
    table.sort(list)
    return list
end
function BI.Colored(t, full)
    local b = BI.TYPES[t]
    return "|cff" .. b.color .. (full and b.full or b.short) .. "|r"
end
function BI.Names(full, sep)
    local out = {}
    for _, t in ipairs(BI.List()) do out[#out + 1] = BI.Colored(t, full) end
    return table.concat(out, sep or ", ")
end

---------------------------------------------------------------------------
-- The gear: equipped items with a biome line
---------------------------------------------------------------------------
local STAT = {
    { "attack power", "AP" }, { "spell power", "SP" }, { "spell damage", "SP" }, { "healing", "HP" },
    { "strength", "STR" }, { "agility", "AGI" }, { "stamina", "STA" }, { "intellect", "INT" },
    { "spirit", "SPI" }, { "armor", "Armor" }, { "defense", "DEF" }, { "dodge", "Dodge" },
    { "parry", "Parry" }, { "block", "Block" }, { "critical", "Crit" }, { "hit", "Hit" },
    { "haste", "Haste" }, { "resistance", "Res" }, { "speed", "Speed" }, { "health", "Health" },
    { "mana", "Mana" },
}
local function Abbr(words)
    words = words:lower()
    for _, s in ipairs(STAT) do
        if words:find(s[1], 1, true) then return s[2] end
    end
    return nil
end

-- \"Increases healing done by up to 24 and damage done by up to 8 for all magical
-- spells ... in Forest and Grassland areas.\" -> \"+24 HP / +8 SP\"
-- \"Use: Restores 63 Mana every 1 sec for 10 sec. This effect is doubled in
-- Mountainous areas.\" -> \"63 Mana/1s, 10s (x2)\"
-- prev: the line before (a biome sentence of its own refers to it)
-- the line without its biome sentence (\"This effect is doubled in ... areas.\")
local function StripBiome(t)
    t = t:gsub("[^%.]*[Dd]oubled in [^%.]*%.?", ""):gsub("[^%.]*[Tt]ripled in [^%.]*%.?", "")
    return t
end
local function Clean(t)
    t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    t = t:gsub("^%s*Equip:%s*", ""):gsub("^%s*Use:%s*", ""):gsub("^%s*Set:%s*", ""):gsub("^%s*Chance on hit:%s*", "")
    t = t:gsub("%s*%(%d+ [%a ]-[Cc]ooldown%)", "")
    return t
end
-- the effect itself, from a sentence without a + stat pattern
local function Describe(l)
    local a, b
    a, b = l:match("restores (%d+) (%a+) every (%d+) sec")
    if a then
        local dur = l:match("for (%d+) sec")
        return ("%s %s/%ss%s"):format(a, b:sub(1, 1):upper() .. b:sub(2), l:match("every (%d+) sec"), dur and (", " .. dur .. "s") or "")
    end
    a, b = l:match("restores (%d+) to (%d+) (%a+)")
    if a then return ("%s-%s %s"):format(a, b, l:match("restores %d+ to %d+ (%a+)")) end
    a = l:match("restores (%d+) (%a+)")
    if a then return ("%s %s"):format(a, l:match("restores %d+ (%a+)")) end
    local when = (l:find("on block", 1, true) and "block") or (l:find("when hit", 1, true) and "hit taken")
        or (l:find("on hit", 1, true) and "hit") or nil
    a, b = l:match("heal[%a ]- for (%d+) to (%d+)")
    if a then return ("Heal %s-%s%s"):format(a, b, when and (" on " .. when) or "") end
    a = l:match("heal[%a ]- for (%d+)")
    if a then return ("Heal %s%s"):format(a, when and (" on " .. when) or "") end
    local x, y, kind = l:match("(%d+) to (%d+) (%a+) damage")
    if x then return ("%s-%s %s dmg%s"):format(x, y, kind, when and (" on " .. when) or "") end
    return nil
end

function BI.Short(line, prev)
    local l = line:lower()
    local mult = (l:find("tripled", 1, true) and "x3") or (l:find("doubled", 1, true) and "x2") or nil
    -- the effect: the line without its biome sentence ("This effect is doubled in ...")
    local effect = l
    if mult then
        effect = StripBiome(l)
        if not effect:find("%d") and prev then effect = prev:lower() end
    end
    effect = Clean(effect)
    local parts = {}
    local function Add(s) for _, p in ipairs(parts) do if p == s then return end end parts[#parts + 1] = s end
    local heal = effect:match("healing[%a ]-by up to (%d+)") or effect:match("healing[%a ]-by (%d+)")
    if heal then Add("+" .. heal .. " HP") end
    local dmg = effect:match("damage done[%a ]-by up to (%d+)") or effect:match("damage[%a ]-by up to (%d+)")
    if dmg and (effect:find("spell", 1, true) or effect:find("magic", 1, true)) then Add("+" .. dmg .. " SP")
    elseif dmg then Add("+" .. dmg .. " Dmg") end
    local mp5 = effect:match("(%d+) mana per 5") or effect:match("(%d+) mana every 5")
    if mp5 then Add("+" .. mp5 .. " MP5") end
    local hp5 = effect:match("(%d+) health per 5") or effect:match("(%d+) health every 5")
    if hp5 then Add("+" .. hp5 .. " HP5") end
    local ap = effect:match("(%d+) attack power") or effect:match("attack power by (%d+)")
    if ap then Add("+" .. ap .. " AP") end
    for n, words in effect:gmatch("%+(%d+)%%? ([%a ]-) in ") do
        local a = Abbr(words)
        if a then Add("+" .. n .. " " .. a) end
    end
    for n, words in effect:gmatch("%+(%d+) ([%a]+)") do
        local a = Abbr(words)
        if a and #parts == 0 then Add("+" .. n .. " " .. a) end
    end
    for words, n in effect:gmatch("([%a ]-) by (%d+)%%") do
        local a = Abbr(words)
        if a then Add("+" .. n .. "% " .. a) end
    end
    if #parts == 0 then
        local d = Describe(effect)
        if d then Add(d) end
    end
    if #parts == 0 then
        -- the first sentence, shortened (the original capitals)
        local src = line
        if mult then
            src = StripBiome(line)
            if not src:find("%d") and prev then src = prev end
            if not src:find("%a") then
                -- the biome clause is inside the only sentence: cut just that clause
                src = line:gsub("[,;]?%s*[%a ]-[Dd]oubled in.*$", ""):gsub("[,;]?%s*[%a ]-[Tt]ripled in.*$", "")
            end
        end
        local s = Clean(src):gsub("^%s+", "")
        s = s:match("^[^%.]*") or s
        if #s > 30 then s = s:sub(1, 28) .. "..." end
        Add(s ~= "" and s or "effect")
    end
    local out = table.concat(parts, " / ")
    if mult then out = out .. " (" .. mult .. ")" end
    return out
end

-- the biome ids a tooltip line names (\"... in Forest and Grassland areas\")
local function LineBiomes(l)
    if not l:find("in ", 1, true) then return nil end
    local found
    for id, b in pairs(BI.TYPES) do
        for _, w in ipairs(b.words) do
            -- "in Forest and Grassland areas", "in deserts", "in snowy areas"
            if l:find("in " .. w, 1, true) or l:find("in the " .. w, 1, true) then
                found = found or {}
                found[id] = true
                break
            end
        end
    end
    return found
end

local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local gear = {}
local function Uncolor(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
function BI.ScanGear()
    gear = {}
    local sets, setOrder = {}, {}     -- set bonuses: once per set (every piece repeats them)
    local api = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    for _, slot in ipairs(SLOTS) do
        local link = GetInventoryItemLink("player", slot)
        if link and api then
            local ok, data = pcall(api, "player", slot)
            local lines = ok and type(data) == "table" and data.lines
            local entry
            -- the item's set: its "Name (2/5)" line (2: pieces worn)
            local setName, have
            for i = 2, lines and #lines or 0 do
                local t = lines[i].leftText
                if Plain(t) and type(t) == "string" then
                    local n, x = Uncolor(t):match("^%s*(.-)%s*%((%d+)/%d+%)%s*$")
                    if n and n ~= "" then setName, have = n, tonumber(x) break end
                end
            end
            local _, _, q = GetItemInfo(link)
            local icon = GetInventoryItemTexture("player", slot)
            for i = 2, lines and #lines or 0 do
                local t = lines[i].leftText
                if Plain(t) and type(t) == "string" then
                    local types = LineBiomes(t:lower())
                    if types then
                        local prev = lines[i - 1] and lines[i - 1].leftText
                        if not (Plain(prev) and type(prev) == "string") then prev = nil end
                        local plain = Uncolor(t)
                        if plain:match("^%s*%(?%d*%)?%s*Set:") then
                            -- a set bonus: one row for the set (its name, the first piece's link)
                            local key = setName or plain
                            local se = sets[key]
                            if not se then
                                se = { slot = slot, link = link, set = setName, types = {}, effects = {}, seen = {},
                                       lines = {}, quality = q or 1, icon = icon }
                                sets[key] = se
                                setOrder[#setOrder + 1] = se
                            end
                            if not se.seen[plain] then
                                se.seen[plain] = true
                                -- worn enough pieces? "(4) Set:" needs 4; without a number the
                                -- line's colour tells (the game greys bonuses not yet active)
                                local need = tonumber(plain:match("^%s*%((%d+)%)"))
                                local setOn
                                if need and have then
                                    setOn = have >= need
                                else
                                    local c = lines[i].leftColor
                                    local r, g, b = c and c.r, c and c.g, c and c.b
                                    if type(r) == "number" and type(g) == "number" and type(b) == "number"
                                        and not ns.IsSecret(r) and math.abs(r - g) < 0.05 and math.abs(g - b) < 0.05 and r < 0.8 then
                                        setOn = false          -- grey
                                    else
                                        setOn = true
                                    end
                                end
                                se.lines[#se.lines + 1] = { types = types, setOn = setOn, need = need }
                                se.have = have
                                for k in pairs(types) do se.types[k] = true end
                                se.effects[#se.effects + 1] = BI.Short(t, prev)
                            end
                        else
                            entry = entry or { slot = slot, link = link, types = {}, effects = {}, quality = q or 1, icon = icon }
                            for k in pairs(types) do entry.types[k] = true end
                            entry.effects[#entry.effects + 1] = BI.Short(t, prev)
                        end
                    end
                end
            end
            if entry then gear[#gear + 1] = entry end
        end
    end
    for _, se in ipairs(setOrder) do gear[#gear + 1] = se end
    return gear
end
function BI.Gear() return gear end
-- a set bonus line counts only with enough pieces worn
local function LineActive(l)
    if not l.setOn then return false end
    for t in pairs(l.types) do if current[t] then return true end end
    return false
end
BI.LineActive = LineActive

function BI.Active(entry)
    if entry.lines then
        for _, l in ipairs(entry.lines) do if LineActive(l) then return true end end
        return false
    end
    for t in pairs(entry.types) do if current[t] then return true end end
    return false
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win
local PAD, ICON, ROW_GAP = 8, 14, 3

local function Row(i)
    win.rows[i] = win.rows[i] or (function()
        local r = CreateFrame("Button", nil, win)
        r:SetHeight(ICON + 2)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ICON, ICON)
        r.icon:SetPoint("LEFT", 0, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = r:CreateFontString(nil, "OVERLAY")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
        r.name:SetJustifyH("LEFT")
        r.eff = r:CreateFontString(nil, "OVERLAY")
        r.eff:SetJustifyH("LEFT")
        r:RegisterForClicks("AnyUp")
        r:SetScript("OnEnter", function(self)
            if not self.slot then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetInventoryItem("player", self.slot)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- the item link: click opens it, Shift + click puts it into the chat line
        r:SetScript("OnClick", function(self)
            if not self.link then return end
            if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                ChatEdit_InsertLink(self.link)
            elseif SetItemRef then
                pcall(SetItemRef, self.link:match("|H(.-)|h") or "", self.link, "LeftButton")
            end
        end)
        return r
    end)()
    return win.rows[i]
end

local function Build()
    if win then return end
    win = CreateFrame("Frame", "HUF_Biomes", UIParent, "BackdropTemplate")
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win.bg = win:CreateTexture(nil, "BACKGROUND")
    win.bg:SetAllPoints()
    win.edge = win:CreateTexture(nil, "BORDER")
    win.edge:SetPoint("TOPLEFT", 0, 0)
    win.edge:SetPoint("TOPRIGHT", 0, 0)
    win.edge:SetHeight(1)
    win.title = win:CreateFontString(nil, "OVERLAY")
    win.title:SetPoint("TOPLEFT", PAD, -PAD)
    win.title:SetJustifyH("LEFT")
    win.empty = win:CreateFontString(nil, "OVERLAY")
    win.empty:SetJustifyH("LEFT")
    win.rows = {}
end

function BI.Frame() return win end

function BI.Place()
    if not win then return end
    local c = C()
    local p = c.point
    local sc = c.scale or 1
    win:SetScale(sc)
    win:ClearAllPoints()
    -- the saved place is in screen units: offsets of a scaled frame count in its own
    win:SetPoint(p[1], UIParent, p[2], (p[3] or 0) / sc, (p[4] or 0) / sc)
end

function BI.Refresh()
    local c = C()
    if not (c and c.enabled) then if win then win:Hide() end return end
    Build()
    local size, font, outline = c.fontSize or 12, c.font, c.outline
    ns.ApplyFont(win.title, font, size, outline)
    ns.ApplyFont(win.empty, font, size - 1, outline)
    win.bg:SetColorTexture(0.03, 0.03, 0.04, c.bgAlpha or 0.75)
    win.edge:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.9)
    local names = BI.Names(false, " · ")
    win.title:SetText(names ~= "" and names or "|cff888888No biome here|r")
    -- rows: active first, then the rest (greyed) when shown
    local list = {}
    for _, e in ipairs(gear) do if BI.Active(e) then list[#list + 1] = e end end
    if c.showInactive then
        for _, e in ipairs(gear) do if not BI.Active(e) then list[#list + 1] = e end end
    end
    local nameW, effW, y = 0, 0, -(PAD + size + 6)
    for i, e in ipairs(list) do
        local r = Row(i)
        local on = BI.Active(e)
        r.slot, r.link = e.slot, e.link
        ns.ApplyFont(r.name, font, size - 1, outline)
        ns.ApplyFont(r.eff, font, size - 1, outline)
        r.icon:SetTexture(e.icon)
        r.icon:SetDesaturated(not on)
        r.icon:SetAlpha(on and 1 or 0.5)
        local name = e.set or e.link:match("%[(.-)%]") or e.link
        -- a set with a bonus still missing pieces: "(2/4)" after its name
        local short = ""
        if e.lines and e.have then
            for _, l in ipairs(e.lines) do
                if not l.setOn and l.need then short = (" |cff6e6e6e(%d/%d)|r"):format(e.have, l.need) break end
            end
        end
        if on then
            local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality]
            r.name:SetText((qc and qc.hex or "|cffffffff") .. "[" .. name .. "]|r" .. short)
        else
            r.name:SetText("|cff6e6e6e[" .. name .. "]|r" .. short)
        end
        if e.lines then
            -- each bonus grey or bright on its own
            local parts = {}
            for i, eff in ipairs(e.effects) do
                local lon = e.lines[i] and LineActive(e.lines[i])
                parts[i] = (lon and "|cffe6e6e6" or "|cff6e6e6e") .. eff .. "|r"
            end
            r.eff:SetText(table.concat(parts, "|cff6e6e6e / |r"))
        else
            r.eff:SetText((on and "|cffe6e6e6" or "|cff6e6e6e") .. table.concat(e.effects, " / ") .. "|r")
        end
        nameW = math.max(nameW, r.name:GetStringWidth())
        effW = math.max(effW, r.eff:GetStringWidth())
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", PAD, y)
        y = y - (ICON + 2 + ROW_GAP)
        r:Show()
    end
    for i = #list + 1, #win.rows do win.rows[i]:Hide() end
    -- the effect column starts at one place for every row
    local effX = ICON + 5 + math.ceil(nameW) + 14
    for i = 1, #list do
        local r = win.rows[i]
        r.eff:ClearAllPoints()
        r.eff:SetPoint("LEFT", r, "LEFT", effX, 0)
        r:SetWidth(effX + math.ceil(effW))
    end
    if #list == 0 then
        win.empty:SetText(#gear == 0 and "|cff888888No biome gear equipped|r" or "|cff888888No biome gear active here|r")
        win.empty:ClearAllPoints()
        win.empty:SetPoint("TOPLEFT", PAD, y)
        win.empty:Show()
        y = y - size - 2
        effW = math.max(effW, win.empty:GetStringWidth())
    else
        win.empty:Hide()
    end
    local w = math.max(win.title:GetStringWidth(), #list > 0 and (effX + effW) or effW, 120) + PAD * 2
    win:SetSize(math.ceil(w), math.ceil(-y + PAD - ROW_GAP))
    BI.Place()
    win:Show()
end

local function Update()
    if not ns.db then return end
    BI.Detect()
    BI.ScanGear()
    BI.Refresh()
    if ns.DataBars and ns.DataBars.UpdateType then pcall(ns.DataBars.UpdateType, "biome") end
end
BI.Update = Update

-- zone changes may come several in a row: one update a moment later
local pending
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function() pending = nil Update() end)
end
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
                      "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do
    ns.On(ev, Soon)
end
ns.OnLogin(Update)
ns.OnRefresh(function() if ns.db then BI.Refresh() end end)
