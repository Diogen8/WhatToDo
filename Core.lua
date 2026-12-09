-- WhatToDo: ranks activities by gold per hour.
--   Farm.lua  - farm spots from Yield's saved sessions (YieldForeverDB or YieldDB), loot revalued at today's prices.
--   Craft.lua - buy reagents on the AH, craft, sell: the player's scanned recipes (Recipes.lua) plus
--               profession-free conversions (enchanting essences).
--   Prices.lua - Auctionator's public API (prices, age, vendor prices) plus its listed-quantity history.
--   UI.lua    - the window and /wtd.
local ADDON_NAME, ns = ...
ns.name = ADDON_NAME
_G.WhatToDo = ns -- for /dump and other addons

ns.DEFAULTS = {
	craftSeconds = 3,      -- cast time when a recipe's own isn't known
	craftOverhead = 1,     -- seconds per craft beyond the cast (clicks, stacking)
	batchOverhead = 240,   -- seconds per craft batch: getting to the AH, buying, posting
	maxBatch = 20,         -- most crafts planned per batch (the market rarely absorbs more at that price)
	supplyShare = 0.5,     -- share of a reagent's listed quantity assumed buyable at the scanned price
	minFarmMinutes = 10,   -- spots with less tracked time are too noisy to rank
	maxPriceAgeDays = 3,   -- skip crafts whose product or AH reagents were last scanned longer ago
	minProfit = 100,       -- copper per craft below which a recipe isn't worth listing
	ahCut = 0.05,
	scanOnOpen = 1,        -- 1: check the top suggestions' prices when the AH opens (Scan.lua)
	results = 15,          -- rows per section
	corrections = 1,       -- 1: correct estimates by the ledger (real sales, purchases, craft times)
	essences = 1,
	minimapAngle = 200,    -- degrees around the minimap edge
	minimapHide = 0,          -- 1: include combining/splitting enchanting essences (no profession needed)
}

local function copyDefaults(into, from)
	for k, v in pairs(from) do
		if into[k] == nil then into[k] = v end
	end
end

function ns.Setting(key)
	local s = WhatToDoDB and WhatToDoDB.settings
	if s and s[key] ~= nil then return s[key] end
	return ns.DEFAULTS[key]
end

function ns.CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- What the lists show: "char" - what this character can do now (its own recipes, the gathering professions
-- it has), or "account" - every character's. Stored per account, default account.
function ns.Scope()
	return (WhatToDoDB and WhatToDoDB.settings and WhatToDoDB.settings.scope) or "account"
end

function ns.SetScope(scope)
	if WhatToDoDB and WhatToDoDB.settings then WhatToDoDB.settings.scope = scope end
	if ns.InvalidateActivities then ns.InvalidateActivities() end
end

function ns.Out(msg) print("|cff33ff99WhatToDo|r: " .. tostring(msg)) end

-- "12g 34s" without icons, for chat and compact text.
function ns.Coin(copper)
	copper = math.floor((copper or 0) + 0.5)
	local neg = copper < 0
	if neg then copper = -copper end
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local text
	if g > 0 then text = string.format("%dg %02ds", g, s)
	elseif s > 0 then text = string.format("%ds %02dc", s, c)
	else text = string.format("%dc", c) end
	return neg and ("-" .. text) or text
end

function ns.ItemName(itemID)
	local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID)
	if not name and GetItemInfo then name = GetItemInfo(itemID) end
	if not name then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
		ns.pendingNames = true
		return "item:" .. itemID
	end
	ns.nameToID = ns.nameToID or {}
	ns.nameToID[name] = itemID
	ns.RememberItemName(itemID, name)
	return name
end

-- Names to item IDs, kept between sessions: an AH sale mail names the item only, and the game resolves a
-- name to an ID only for items you hold - sold ones are gone from the bags (0.26). Filled from ItemName,
-- bag scans and posts.
function ns.RememberItemName(itemID, name)
	if not (WhatToDoDB and itemID and name) or name:find("^item:") then return end
	WhatToDoDB.itemIds = WhatToDoDB.itemIds or {}
	WhatToDoDB.itemIds[name] = itemID
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
	if event == "ADDON_LOADED" and name == ADDON_NAME then
		WhatToDoDB = type(WhatToDoDB) == "table" and WhatToDoDB or {}
		WhatToDoDB.settings = WhatToDoDB.settings or {}
		WhatToDoDB.recipes = WhatToDoDB.recipes or {}
		WhatToDoDB.chars = WhatToDoDB.chars or {}
		WhatToDoDB.version = 1
		copyDefaults(WhatToDoDB.settings, {}) -- defaults stay in ns.DEFAULTS; only changed values are saved
		self:UnregisterEvent("ADDON_LOADED")
		if ns.OnLoad then ns.OnLoad() end
	end
end)

-- Activities of one kind ("craft", "learn", "farm", "mining", "herbalism", "skinning", "fishing"), or of
-- every kind (nil / "all"), best first.
-- Working the activities out is heavy (every recipe runs the 300-scenario model), so the lists are cached:
-- reused for two minutes, or until something changes them (ns.InvalidateActivities: refresh button,
-- settings, language, scope, AH closed, mail closed, data received). The minimap tooltip takes the cached
-- lists however old (allowStale), so hovering never recomputes when there's something to show.
local cache = {}
local MAX_AGE = 120

function ns.InvalidateActivities() cache = {} end

local function activities(kind, allowStale)
	local c = cache[kind]
	if c and c.scope == ns.Scope() and (allowStale or GetTime() - c.t < MAX_AGE) then return c.list end
	local list
	if kind == "farm" then list = ns.FarmActivities and ns.FarmActivities() or {}
	else list = ns.CraftActivities and ns.CraftActivities() or {} end
	cache[kind] = { list = list, t = GetTime(), scope = ns.Scope() }
	return list
end

function ns.Rank(filter, allowStale)
	local list = {}
	local all = (filter == nil or filter == "all")
	local crafting = (filter == "craft" or filter == "learn")
	local function take(acts)
		for _, a in ipairs(acts) do
			if all or a.kind == filter then list[#list + 1] = a end
		end
	end
	if all or not crafting then take(activities("farm", allowStale)) end
	if all or crafting then take(activities("craft", allowStale)) end
	table.sort(list, function(a, b) return a.perHour > b.perHour end)
	return list
end

-- Fill the cache once after login, so the first hover over the minimap button doesn't do the work.
local warm = CreateFrame("Frame")
warm:RegisterEvent("PLAYER_ENTERING_WORLD")
warm:SetScript("OnEvent", function(self)
	self:UnregisterAllEvents()
	C_Timer.After(20, function() pcall(ns.Rank, "all") end)
end)
