-- Market: how much buyers want an item, beyond its price. Only consumables, materials for professions and
-- items a quest asks for are trusted to sell; for gear and anything else two signals cut the chance:
--   level:   the further the item's required level is from the median level of the players around, the fewer
--            buyers (starter axes and end-game gear hardly sell). Players are counted as you see them
--            (target, mouseover, nameplates, group, /who results) in WhatToDoDB.seenPlayers.
--   glut:    many units listed day after day (sellers undercutting each other to get rid of them), and more
--            so when the price keeps sliding.
-- Model.lua multiplies the starting sell-through and demand of an item by ns.MarketFactor; your own sales
-- of the item still move it from there.
local _, ns = ...
local T = function(s) return ns.T(s) end

---------------------------------------------------------------------------
-- Quest items (QuestItems.lua)
---------------------------------------------------------------------------
local questItems
function ns.IsQuestItem(itemID)
	if not questItems then
		questItems = {}
		for id in (ns.QUEST_ITEM_DATA or ""):gmatch("%d+") do questItems[tonumber(id)] = true end
	end
	return questItems[itemID] == true
end

---------------------------------------------------------------------------
-- Players around: their median level
---------------------------------------------------------------------------
local KEEP_DAYS, MAX_PLAYERS, MIN_SAMPLE = 14, 3000, 30

local function remember(key, level)
	if not (WhatToDoDB and key and type(level) == "number" and level > 0) then return end
	WhatToDoDB.seenPlayers = WhatToDoDB.seenPlayers or {}
	WhatToDoDB.seenPlayers[key] = { l = level, t = time() }
end

local function rememberUnit(unit)
	if not (UnitExists(unit) and UnitIsPlayer(unit)) or UnitIsUnit(unit, "player") then return end
	remember(UnitGUID(unit), UnitLevel(unit))
end

local function rememberWho()
	local count = C_FriendList and C_FriendList.GetNumWhoResults and C_FriendList.GetNumWhoResults() or 0
	for i = 1, count do
		local info = C_FriendList.GetWhoInfo(i)
		if info and info.fullName then remember("who:" .. info.fullName, info.level) end
	end
end

local watch = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "GROUP_ROSTER_UPDATE", "WHO_LIST_UPDATE" }) do
	pcall(watch.RegisterEvent, watch, event)
end
watch:SetScript("OnEvent", function(_, event, unit)
	if event == "WHO_LIST_UPDATE" then pcall(rememberWho) return end
	if event == "GROUP_ROSTER_UPDATE" then
		for i = 1, 4 do pcall(rememberUnit, "party" .. i) end
		for i = 1, 40 do pcall(rememberUnit, "raid" .. i) end
		return
	end
	pcall(rememberUnit, event == "PLAYER_TARGET_CHANGED" and "target" or event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or unit)
end)

local medianCache, medianAt
-- Median level of the players seen in the last two weeks, and how many; with too few seen, your highest
-- character's level (nil sample).
function ns.PlayerMedianLevel()
	if medianAt and GetTime() - medianAt < 60 then return medianCache[1], medianCache[2] end
	local levels, now, n = {}, time(), 0
	local seen = (WhatToDoDB and WhatToDoDB.seenPlayers) or {}
	for key, p in pairs(seen) do
		if now - p.t > KEEP_DAYS * 86400 then seen[key] = nil else levels[#levels + 1] = p.l end
	end
	n = #levels
	if n > MAX_PLAYERS then -- keep the store small: drop the oldest
		local keys = {}
		for key, p in pairs(seen) do keys[#keys + 1] = { key, p.t } end
		table.sort(keys, function(a, b) return a[2] < b[2] end)
		for i = 1, n - MAX_PLAYERS do seen[keys[i][1]] = nil end
	end
	local median
	if n >= MIN_SAMPLE then
		table.sort(levels)
		median = levels[math.floor((n + 1) / 2)]
	else
		median = 0
		for _, c in pairs((WhatToDoDB and WhatToDoDB.chars) or {}) do median = math.max(median, c.level or 0) end
		if median <= 0 then median = UnitLevel("player") end
		n = nil
	end
	medianCache, medianAt = { median, n }, GetTime()
	return median, n
end

---------------------------------------------------------------------------
-- The factor
---------------------------------------------------------------------------
local LEVEL_SCALE, LEVEL_FLOOR = 15, 0.1
local GLUT_UNITS = 8 -- listed units at which the chance halves
local SLIDE = 0.75   -- recent prices below 75% of the earlier ones: sellers are dumping

local function listedHistory(itemID)
	if not ns.HasAuctionator() or not Auctionator.Database.GetPriceHistory then return nil end
	local ok, history = pcall(Auctionator.Database.GetPriceHistory, Auctionator.Database, tostring(itemID))
	if ok and type(history) == "table" then return history end
end

local function median(list)
	if #list == 0 then return nil end
	table.sort(list)
	local mid = (#list + 1) / 2
	return (list[math.floor(mid)] + list[math.ceil(mid)]) / 2
end

local cache = {}
-- Multiplier (0..1) for an item's sell-through and demand, and the reasons as tooltip lines.
function ns.MarketFactor(itemID, group)
	group = group or (ns.ItemGroup and ns.ItemGroup(itemID))
	if group == "consumable" or group == "material" then return 1, {} end
	if ns.IsQuestItem(itemID) then return 1, { T("потрібен на квест") } end
	local c = cache[itemID]
	if c and GetTime() - c.at < 120 then return c.f, c.why end

	local f, why = 1, {}
	-- level
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local reqLevel = getInfo and select(5, getInfo(itemID))
	if type(reqLevel) == "number" and reqLevel > 1 then
		local playersLevel, sample = ns.PlayerMedianLevel()
		local d = math.abs(reqLevel - playersLevel)
		local lf = math.max(LEVEL_FLOOR, math.exp(-(d / LEVEL_SCALE) ^ 2))
		if lf < 0.95 then
			f = f * lf
			why[#why + 1] = string.format(T("рівень %d, гравці ~%d%s: x%.2f"), reqLevel, playersLevel,
				sample and "" or T(" (мало даних)"), lf)
		end
	end
	-- glut
	local history = listedHistory(itemID)
	if history and #history >= 2 then
		local listed, recent, earlier = {}, {}, {}
		for i = 1, math.min(#history, 7) do
			if type(history[i].available) == "number" then listed[#listed + 1] = history[i].available end
		end
		for i = 1, math.min(#history, 10) do
			local p = history[i].minSeen
			if type(p) == "number" and p > 0 then
				if i <= 3 then recent[#recent + 1] = p else earlier[#earlier + 1] = p end
			end
		end
		local units = median(listed)
		if units and units >= 2 then
			local gf = 1 / (1 + units / GLUT_UNITS)
			f = f * gf
			why[#why + 1] = string.format(T("на аукціоні ~%d шт. щодня: x%.2f"), math.floor(units + 0.5), gf)
		end
		local r, e = median(recent), median(earlier)
		if r and e and #earlier >= 3 and r < e * SLIDE then
			f = f * 0.7
			why[#why + 1] = string.format(T("ціна сповзає (%s -> %s): x0.70"), ns.Coin(e), ns.Coin(r))
		end
	end
	f = math.max(f, 0.03)
	cache[itemID] = { f = f, why = why, at = GetTime() }
	return f, why
end
