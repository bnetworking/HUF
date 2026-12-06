-- HUF: what an item disenchants into, in its tooltip (Utility Frames > Tooltips).
-- Classic rules (WoW: Forever, levels 1-60), by the item's required level, kind
-- and quality:
--   uncommon armor  : 75% dust, 20% essence, 5% shard
--   uncommon weapon : 75% essence, 20% dust, 5% shard
--   rare            : 100% shard (a rare Nexus Crystal from level 51)
--   epic            : shards up to level 50, Nexus Crystals above
-- Table: wow-professions.com's WoW Forever disenchanting guide (required level,
-- as on the tooltip). ns.db.tooltip.disenchant = AUTO (when you know
-- Enchanting, default) | ON | OFF.

local _, ns = ...

local DE = {}
ns.Disenchant = DE

-- item ids + English names (used until the game has the item cached)
local M = {
    strange = { 10940, "Strange Dust" }, soul = { 11083, "Soul Dust" }, vision = { 11137, "Vision Dust" },
    dream = { 11176, "Dream Dust" }, illusion = { 16204, "Illusion Dust" },
    lmagic = { 10938, "Lesser Magic Essence" }, gmagic = { 10939, "Greater Magic Essence" },
    lastral = { 10998, "Lesser Astral Essence" }, gastral = { 11082, "Greater Astral Essence" },
    lmystic = { 11134, "Lesser Mystic Essence" }, gmystic = { 11135, "Greater Mystic Essence" },
    lnether = { 11174, "Lesser Nether Essence" }, gnether = { 11175, "Greater Nether Essence" },
    leternal = { 16202, "Lesser Eternal Essence" }, geternal = { 16203, "Greater Eternal Essence" },
    sglimmer = { 10978, "Small Glimmering Shard" }, lglimmer = { 11084, "Large Glimmering Shard" },
    sglow = { 11138, "Small Glowing Shard" }, lglow = { 11139, "Large Glowing Shard" },
    sradiant = { 11177, "Small Radiant Shard" }, lradiant = { 11178, "Large Radiant Shard" },
    sbrilliant = { 14343, "Small Brilliant Shard" }, lbrilliant = { 14344, "Large Brilliant Shard" },
    nexus = { 20725, "Nexus Crystal" },
}

-- { up to required level, dust, dust amount, essence, essence amount, shard }
local ROWS = {
    { 10, "strange", "1-2", "lmagic", "1-2", nil },
    { 15, "strange", "2-3", "gmagic", "1-2", "sglimmer" },
    { 20, "strange", "4-6", "lastral", "1-2", "sglimmer" },
    { 25, "soul", "1-2", "gastral", "1-2", "lglimmer" },
    { 30, "soul", "2-5", "lmystic", "1-2", "sglow" },
    { 35, "vision", "1-2", "gmystic", "1-2", "lglow" },
    { 40, "vision", "2-5", "lnether", "1-2", "sradiant" },
    { 45, "dream", "1-2", "gnether", "1-2", "lradiant" },
    { 50, "dream", "2-5", "leternal", "1-2", "sbrilliant" },
    { 55, "illusion", "1-2", "geternal", "1-2", "lbrilliant" },
    { 999, "illusion", "2-5", "geternal", "1-3", "lbrilliant" },
}

local function Row(level)
    for _, r in ipairs(ROWS) do if level <= r[1] then return r end end
    return ROWS[#ROWS]
end

local function Mat(key)
    local m = M[key]
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(m[1]) or GetItemInfo(m[1])
    if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, m[1]) end
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(m[1]) or GetItemIcon and GetItemIcon(m[1])
    return (icon and ("|T%s:0|t "):format(icon) or "") .. (name or m[2])
end

-- the lines for one item: { {chance text, material text}, ... } or nil
function DE.Lines(link)
    if type(link) ~= "string" then return nil end
    local _, _, quality, ilvl, minLevel, _, _, _, equipLoc, _, _, classID = GetItemInfo(link)
    if not quality or quality < 2 or quality > 4 then return nil end
    if classID ~= 2 and classID ~= 4 then return nil end                  -- weapons and armour only
    if equipLoc == "" or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" or equipLoc == nil then return nil end
    local level = (minLevel and minLevel > 0) and minLevel or math.max(1, (ilvl or 5) - 5)
    local r = Row(level)
    local dust = ("%s |cffffffffx%s|r"):format(Mat(r[2]), r[3])
    local ess = ("%s |cffffffffx%s|r"):format(Mat(r[4]), r[5])
    local shard = r[6] and Mat(r[6])
    if quality == 2 then
        local weapon = classID == 2
        local lines = {}
        local big, small = weapon and ess or dust, weapon and dust or ess
        lines[#lines + 1] = { shard and "75%" or "80%", big }
        lines[#lines + 1] = { "20%", small }
        if shard then lines[#lines + 1] = { "5%", shard } end
        return lines
    elseif quality == 3 then
        local lines = { { "100%", shard or Mat("sglimmer") } }
        if level > 50 then lines[#lines + 1] = { "0.5%", Mat("nexus") } end
        return lines
    else
        if level > 50 then return { { "100%", ("%s |cffffffffx1-2|r"):format(Mat("nexus")) } } end
        return { { "100%", ("%s |cffffffffx2-4|r"):format(shard or Mat("sglimmer")) } }
    end
end

-- do you know Enchanting? (profession skill line 333, or the Disenchant spell)
local known
function DE.KnowsEnchanting()
    if known ~= nil then return known end
    local found = false
    if GetProfessions then
        local ok, a, b = pcall(GetProfessions)
        for _, i in ipairs(ok and { a, b } or {}) do
            local skillLine = i and select(7, GetProfessionInfo(i))
            if skillLine == 333 then found = true end
        end
    end
    if not found then
        for _, fn in ipairs({ IsPlayerSpell, IsSpellKnown }) do
            if type(fn) == "function" then
                local ok, v = pcall(fn, 13262)
                if ok and v == true then found = true break end
            end
        end
    end
    known = found
    return found
end
local function Forget() known = nil end
ns.On("SKILL_LINES_CHANGED", Forget)
ns.On("LEARNED_SPELL_IN_TAB", Forget)
ns.On("SPELLS_CHANGED", Forget)

function DE.Wanted()
    local c = ns.db and ns.db.tooltip
    if not (c and c.enabled) then return false end
    local mode = c.disenchant or "AUTO"
    if mode == "OFF" then return false end
    if mode == "ON" then return true end
    return DE.KnowsEnchanting()
end

local function OnItem(tt)
    if not (tt == GameTooltip or tt == ItemRefTooltip) or (tt.IsForbidden and tt:IsForbidden()) then return end
    if not DE.Wanted() then return end
    local ok, _, link = pcall(tt.GetItem, tt)
    if not ok or ns.IsSecret(link) then return end
    local lines = DE.Lines(link)
    if not lines then return end
    tt:AddLine("Disenchants into:", 0.6, 0.4, 1)
    for _, l in ipairs(lines) do
        tt:AddDoubleLine("  " .. l[2], l[1], 1, 0.82, 0, 0.8, 0.8, 0.8)
    end
end

ns.OnLogin(function()
    local TDP = TooltipDataProcessor
    local T = Enum and Enum.TooltipDataType
    if TDP and TDP.AddTooltipPostCall and T and T.Item then
        TDP.AddTooltipPostCall(T.Item, function(tt) pcall(OnItem, tt) end)
    end
end)
