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
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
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
-- (link: an item link or an item ID; second result: why not, for the report)
function DE.Lines(link)
    if type(link) ~= "string" and type(link) ~= "number" then return nil, "no item" end
    local _, _, quality, ilvl, minLevel, _, _, _, equipLoc, _, _, classID = GetItemInfo(link)
    if not quality then
        if type(link) == "number" and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, link) end
        return nil, "item not loaded yet"
    end
    if quality < 2 or quality > 4 then return nil, "quality " .. tostring(quality) end
    if classID ~= 2 and classID ~= 4 then return nil, "class " .. tostring(classID) end   -- weapons and armour only
    if equipLoc == "" or equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" or equipLoc == nil then return nil, "slot " .. tostring(equipLoc) end
    local level = (minLevel and minLevel > 0) and minLevel or math.max(1, (ilvl or 5) - 5)
    local r = Row(level)
    -- one result: { chance text, material text, chance (0-1), material id, fewest, most }
    local function Res(chance, key, amount)
        local lo, hi = 1, 1
        if amount then
            lo, hi = amount:match("^(%d+)%-(%d+)$")
            lo, hi = tonumber(lo) or tonumber(amount) or 1, tonumber(hi) or tonumber(amount) or 1
        end
        local text = amount and ("%s |cffffffffx%s|r"):format(Mat(key), amount) or Mat(key)
        local pct = chance * 100
        local ctext = (pct % 1 == 0) and ("%d%%"):format(pct) or ("%.1f%%"):format(pct)
        return { ctext, text, chance = chance, id = M[key][1], lo = lo, hi = hi }
    end
    local shard = r[6]
    if quality == 2 then
        local weapon = classID == 2
        local lines = {}
        local bigKey, bigAmt = r[2], r[3]          -- dust
        local smallKey, smallAmt = r[4], r[5]      -- essence
        if weapon then bigKey, bigAmt, smallKey, smallAmt = smallKey, smallAmt, bigKey, bigAmt end
        lines[#lines + 1] = Res(shard and 0.75 or 0.80, bigKey, bigAmt)
        lines[#lines + 1] = Res(0.20, smallKey, smallAmt)
        if shard then lines[#lines + 1] = Res(0.05, shard) end
        return lines
    elseif quality == 3 then
        local lines = { Res(1, shard or "sglimmer") }
        if level > 50 then lines[#lines + 1] = Res(0.005, "nexus") end
        return lines
    else
        if level > 50 then return { Res(1, "nexus", "1-2") } end
        return { Res(1, shard or "sglimmer", "2-4") }
    end
end

---------------------------------------------------------------------------
-- prices (Auctionator) and the best thing to do with the item
---------------------------------------------------------------------------
local function AH()
    local api = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
    return api
end
DE.HasAuctionator = function() return AH() ~= nil end

-- Auctionator's price of one (copper), nil when unknown
local function PriceOf(id, link)
    local api = AH()
    if not api then return nil end
    local ok, p
    if link and api.GetAuctionPriceByItemLink then ok, p = pcall(api.GetAuctionPriceByItemLink, "HUF", link) end
    if (not ok or type(p) ~= "number") and id and api.GetAuctionPriceByItemID then ok, p = pcall(api.GetAuctionPriceByItemID, "HUF", id) end
    if ok and type(p) == "number" and p > 0 then return p end
    return nil
end
DE.PriceOf = PriceOf

local function Money(c)
    c = math.floor((c or 0) + 0.5)
    if ns.Bags and ns.Bags.Money then return ns.Bags.Money(c) end
    return GetCoinTextureString and GetCoinTextureString(c) or tostring(c)
end

-- worth of disenchanting: sum of chance x average amount x price of one;
-- nil (and how many results had no price) when a result has no price
local function DisenchantWorth(lines)
    local sum, missing = 0, 0
    for _, l in ipairs(lines) do
        local p = PriceOf(l.id)
        l.price = p
        if p then sum = sum + l.chance * (l.lo + l.hi) / 2 * p
        elseif l.chance >= 0.01 then missing = missing + 1 end      -- a 0.5% crystal doesn't block the sum
    end
    if missing > 0 then return nil, missing end
    return sum, 0
end
DE.DisenchantWorth = DisenchantWorth

-- { label, copper } of each way that has a value, best first
function DE.Advice(item, lines)
    local link = type(item) == "string" and item or nil
    local id = type(item) == "number" and item or (link and tonumber(link:match("item:(%d+)")))
    local options = {}
    local de = DisenchantWorth(lines)
    if de and de > 0 then options[#options + 1] = { "Disenchanting", de, "~" } end
    local ah = PriceOf(id, link)
    if ah then options[#options + 1] = { "Auction House", ah } end
    local sell = select(11, GetItemInfo(item))
    if type(sell) == "number" and sell > 0 then options[#options + 1] = { "Vendoring", sell } end
    table.sort(options, function(a, b) return a[2] > b[2] end)
    return options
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

DE.last = "no item tooltip seen yet"
DE.hook = "none"
local function OnItem(tt, data)
    if not (tt == GameTooltip or tt == ItemRefTooltip) or (tt.IsForbidden and tt:IsForbidden()) then return end
    if not DE.Wanted() then DE.last = "not wanted (setting / Enchanting)" return end
    -- the item: the tooltip data's ID (like the bag counts), else the tooltip's link
    local item = data and data.id
    if ns.IsSecret(item) or type(item) ~= "number" then
        item = nil
        local hl = data and data.hyperlink
        if type(hl) == "string" and not ns.IsSecret(hl) then item = hl end
    end
    if not item and tt.GetItem then
        local ok, _, link = pcall(tt.GetItem, tt)
        if ok and type(link) == "string" and not ns.IsSecret(link) then item = link end
    end
    if not item then DE.last = "no item ID / link on the tooltip" return end
    if tt.hufDEFor == item then return end
    local lines, why = DE.Lines(item)
    if not lines then DE.last = ("item %s: %s"):format(tostring(item), tostring(why)) return end
    DE.last = ("item %s: %d lines added"):format(tostring(item), #lines)
    tt.hufDEFor = item
    tt:AddLine("Disenchants into:", 0.6, 0.4, 1)
    local prices = DE.HasAuctionator() and (ns.db.tooltip.disenchantPrices ~= false)
    if prices then DisenchantWorth(lines) end         -- fills l.price
    for _, l in ipairs(lines) do
        local right = l[1]
        -- the price of one (an "x1-3" result: of one of them)
        if prices then right = right .. "  " .. (l.price and Money(l.price) or "|cff6e6e6e?|r") end
        tt:AddDoubleLine("  " .. l[2], right, 1, 0.82, 0, 0.8, 0.8, 0.8)
    end
    if prices then
        local options = DE.Advice(item, lines)
        if #options > 0 then
            local best = options[1]
            local others = {}
            for i = 2, #options do
                local o = options[i]
                others[#others + 1] = ({ Disenchanting = "DE", ["Auction House"] = "AH", Vendoring = "Vendor" })[o[1]] .. " " .. (o[3] or "") .. Money(o[2])
            end
            tt:AddDoubleLine("Best: " .. best[1] .. " (" .. (best[3] or "") .. Money(best[2]) .. ")",
                table.concat(others, "  "), 0.25, 1, 0.4, 0.55, 0.55, 0.55)
        end
    end
end

ns.OnLogin(function()
    local TDP = TooltipDataProcessor
    local T = Enum and Enum.TooltipDataType
    if TDP and TDP.AddTooltipPostCall and T and T.Item then
        TDP.AddTooltipPostCall(T.Item, function(tt, data)
            local ok, err = pcall(OnItem, tt, data)
            if not ok then DE.last = "error: " .. tostring(err) end
        end)
        DE.hook = "TooltipDataProcessor"
    else
        -- older tooltips: the item event on the tooltip itself
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt and tt.HookScript and tt:HasScript("OnTooltipSetItem") then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local ok, err = pcall(OnItem, self, nil)
                    if not ok then DE.last = "error: " .. tostring(err) end
                end)
                DE.hook = "OnTooltipSetItem"
            end
        end
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then tt:HookScript("OnTooltipCleared", function(self) self.hufDEFor = nil end) end
    end
end)

function DE.Report(add)
    local c = ns.db and ns.db.tooltip or {}
    add(("disenchant: mode=%s tooltips=%s enchanting=%s hook=%s auctionator=%s prices=%s last=%s"):format(tostring(c.disenchant),
        tostring(c.enabled), tostring(DE.KnowsEnchanting()), DE.hook, tostring(DE.HasAuctionator()),
        tostring(c.disenchantPrices ~= false), tostring(DE.last)))
end
