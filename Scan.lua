-- Quick price check when the AH opens: the items behind the top suggestions (products, reagents, the
-- main drops of the best spots) are looked up one by one, exact name, cheapest first. Prices go into
-- Auctionator's database (so its tooltips, the freshness hook in Prices.lua and everything else see them)
-- and the cheapest listings are kept here too: the real cost of buying N units (ns.ScanBuyCost).
-- Polite to Auctionator and to you: it waits while Auctionator searches, scans or posts, and stops for a
-- few seconds whenever anyone else sends a search.
local _, ns = ...
local T = function(s) return ns.T(s) end

local TOP_ACTIVITIES = 12   -- suggestions whose items are checked
local MAX_ITEMS = 40        -- items per check
local RESCAN_MINUTES = 15   -- an item checked this recently is skipped
local MAX_PAGES = 2         -- 50 listings a page, cheapest first
local KEEP_LISTINGS = 20
local DEPTH_HOURS = 2       -- listings this old still count for the cost of buying
local PAGE_TIMEOUT = 8
local FOREIGN_PAUSE = 5

local queue, current = {}, nil
local running, sending, lastForeign = false, false, 0
local started, checked, changes, token = 0, 0, {}, 0

local function store()
	WhatToDoDB.scan = WhatToDoDB.scan or {}
	return WhatToDoDB.scan
end

local function itemName(id)
	local name = (C_Item and C_Item.GetItemInfo or GetItemInfo)(id)
	if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	return name
end

-- Auctionator busy: its search or full scan running, or its queue waiting.
local function auctionatorBusy()
	local ah = Auctionator and Auctionator.AH
	if not ah then return false end
	local scan = ah.Internals and ah.Internals.scan
	if scan and scan.scanRunning then return true end
	if ah.Queue and ah.Queue.queue and #ah.Queue.queue > 0 then return true end
	local full = Auctionator.State and Auctionator.State.FullScanFrameRef
	return full and full.inProgress or false
end

local function ready()
	if auctionatorBusy() or GetTime() - lastForeign < FOREIGN_PAUSE then return false end
	local ah = Auctionator and Auctionator.AH
	if ah and ah.IsNotThrottled then
		local ok, r = pcall(ah.IsNotThrottled)
		if ok and not r then return false end
	end
	return CanSendAuctionQuery == nil or CanSendAuctionQuery()
end

-- The items to check, most important first: per suggestion its scanItems (Craft.lua / Farm.lua).
function ns.ScanTargets()
	local list, seen, now = {}, {}, time()
	local ok, ranked = pcall(ns.Rank, "all", true)
	if not ok or type(ranked) ~= "table" then return list end
	for i = 1, math.min(TOP_ACTIVITIES, #ranked) do
		for _, id in ipairs(ranked[i].scanItems or {}) do
			if #list >= MAX_ITEMS then return list end
			local s = store()[id]
			if not seen[id] and not (s and now - s.t < RESCAN_MINUTES * 60) then
				seen[id] = true
				local name = itemName(id)
				if name then list[#list + 1] = { id = id, name = name, page = 0, listings = {}, qty = 0, seenListings = 0 } end
			end
		end
	end
	return list
end

local sendNext

local function record(item, total)
	local listings = item.listings
	table.sort(listings, function(a, b) return a.u < b.u end)
	local before = ns.AuctionPrice and ns.AuctionPrice(item.id)
	local entry = { t = time(), n = total, l = {} }
	if #listings > 0 then
		local qty = item.qty
		if total > item.seenListings and item.seenListings > 0 then qty = math.floor(qty * total / item.seenListings + 0.5) end
		entry.m, entry.a = listings[1].u, qty
		for i = 1, math.min(KEEP_LISTINGS, #listings) do
			local l = listings[i]
			entry.l[i] = { l.u, l.c, l.own and 1 or nil }
		end
		if ns.HasAuctionator() and Auctionator.Database.SetPrice then
			pcall(Auctionator.Database.SetPrice, Auctionator.Database, tostring(item.id), entry.m, qty)
		end
		if before and math.abs(entry.m - before) / before >= 0.1 then
			changes[#changes + 1] = { id = item.id, from = before, to = entry.m }
		end
	else
		entry.a = 0
		if before then changes[#changes + 1] = { id = item.id, from = before } end
	end
	store()[item.id] = entry
	checked = checked + 1
end

local function finish(stopped)
	running, current = false, nil
	if checked == 0 then return end
	ns.InvalidateActivities()
	local msg = string.format(T("WhatToDo: перевірив ціни %d предметів за %d с"), checked, math.floor(GetTime() - started + 0.5))
	if stopped then msg = msg .. T(" (перервано)") end
	if #changes > 0 then
		local parts = {}
		for i = 1, math.min(5, #changes) do
			local c = changes[i]
			parts[i] = ns.ItemName(c.id) .. " " .. ns.Coin(c.from) .. " -> " .. (c.to and ns.Coin(c.to) or T("немає"))
		end
		msg = msg .. string.format(T(", змінилось %d: "), #changes) .. table.concat(parts, ", ")
	else
		msg = msg .. T(", змін немає")
	end
	print(msg)
	local ok, ranked = pcall(ns.Rank, "all")
	if ok and ranked and ranked[1] then
		print(string.format(T("WhatToDo: найкраще зараз - %s, %s/год"), ranked[1].title, ns.Coin(ranked[1].perHour)))
	end
	if ns.Refresh and ns.IsShown and ns.IsShown() then ns.Refresh() end
end

local function readPage()
	local item = current
	if not item then return end
	item.waiting = false
	local batch, total = GetNumAuctionItems("list")
	batch, total = batch or 0, total or batch or 0
	local me = UnitName("player")
	for i = 1, batch do
		local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemID = GetAuctionItemInfo("list", i)
		if itemID == item.id then
			item.seenListings = item.seenListings + 1
			if buyout and buyout > 0 and count and count > 0 then
				item.listings[#item.listings + 1] = { u = math.ceil(buyout / count), c = count, own = owner == me }
				item.qty = item.qty + count
			end
		end
	end
	if total > 50 * (item.page + 1) and item.page + 1 < MAX_PAGES then
		item.page = item.page + 1
		table.insert(queue, 1, item)
	else
		record(item, total)
	end
	current = nil
	C_Timer.After(0.1, sendNext)
end

sendNext = function()
	if not running then return end
	if not (AuctionFrame and AuctionFrame:IsShown()) and not ns.ahOpen then return finish(true) end
	if current then return end
	if not ready() then C_Timer.After(0.5, sendNext); return end
	local item = table.remove(queue, 1)
	if not item then return finish() end
	current, item.waiting = item, true
	token = token + 1
	local mine = token
	if SortAuctionSetSort then pcall(SortAuctionSetSort, "list", "unitprice") end
	sending = true
	local ok = pcall(QueryAuctionItems, item.name, nil, nil, item.page, nil, nil, false, true, nil)
	sending = false
	if not ok then current = nil; C_Timer.After(0.5, sendNext); return end
	C_Timer.After(PAGE_TIMEOUT, function()
		if current == item and token == mine and item.waiting then -- no answer: skip the item
			current = nil
			sendNext()
		end
	end)
end

-- Someone else's search: give the page back (ours is retried later) and pause.
if hooksecurefunc and QueryAuctionItems then
	hooksecurefunc("QueryAuctionItems", function()
		if sending then return end
		lastForeign = GetTime()
		if current and current.waiting then
			current.waiting = false
			table.insert(queue, 1, current)
			current = nil
			token = token + 1
			C_Timer.After(FOREIGN_PAUSE, sendNext)
		end
	end)
end

function ns.StartScan(manual)
	if running then return end
	if not (ns.ahOpen or (AuctionFrame and AuctionFrame:IsShown())) then
		if manual then print(T("WhatToDo: відкрийте аукціон, тоді перевірю ціни")) end
		return
	end
	queue = ns.ScanTargets()
	if #queue == 0 then
		if manual then print(T("WhatToDo: усе з топу перевірено нещодавно")) end
		return
	end
	running, current, checked, changes, started = true, nil, 0, {}, GetTime()
	print(string.format(T("WhatToDo: перевіряю ціни %d предметів з топу..."), #queue))
	sendNext()
end

function ns.ScanRunning() return running end

local pending
local frame = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE" }) do pcall(frame.RegisterEvent, frame, e) end
frame:SetScript("OnEvent", function(_, event)
	if event == "AUCTION_HOUSE_SHOW" then
		ns.ahOpen = true
		if ns.Setting("scanOnOpen") == 1 then C_Timer.After(2, function() ns.StartScan(false) end) end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		ns.ahOpen = false
		if running then finish(true) end
	elseif current and current.waiting and not pending then
		-- the page fills in over a few events; read it once they settle
		pending = true
		C_Timer.After(0.3, function() pending = false; if current and current.waiting then readPage() end end)
	end
end)

-- The checked listing of an item, if checked within `hours`: { t, m = cheapest, a = units, l = listings }.
function ns.ScanEntry(itemID, hours)
	local s = WhatToDoDB and WhatToDoDB.scan and WhatToDoDB.scan[itemID]
	if s and time() - s.t <= (hours or DEPTH_HOURS) * 3600 then return s end
end

-- Average price per unit of buying `units` of the item, cheapest listings first (not your own), from a
-- check within 2 hours; nil without one. Past the kept listings: the dearest kept price.
function ns.ScanBuyCost(itemID, units)
	local s = ns.ScanEntry(itemID)
	if not s or not s.l or #s.l == 0 or units <= 0 then return nil end
	local left, cost, last = units, 0, nil
	for _, l in ipairs(s.l) do
		if not l[3] then
			local take = math.min(left, l[2])
			cost, left, last = cost + take * l[1], left - take, l[1]
			if left <= 0 then break end
		end
	end
	if not last then return nil end
	if left > 0 then cost = cost + left * last end
	return cost / units
end

-- Prune entries older than a week at login.
local prune = CreateFrame("Frame")
prune:RegisterEvent("PLAYER_LOGIN")
prune:SetScript("OnEvent", function()
	local s = WhatToDoDB and WhatToDoDB.scan
	if not s then return end
	local cutoff = time() - 7 * 86400
	for id, e in pairs(s) do if e.t < cutoff then s[id] = nil end end
end)
