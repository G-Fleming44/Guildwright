-- A copy of the guild bank, taken whenever you open it, so it can be read anywhere.
-- Officers choose which tabs are shared with members; nothing is shared by default.
--
-- Bank: { money, tabs = { [index] = { name, icon, t = scanned, by, items = { [slot] = { id, count, link } } } } }
local _, ns = ...

local Bank = {}
ns.Bank = Bank

Bank.SLOTS = 98
Bank.COLUMNS = 14
local MAX_TABS = 8

local open, queue = false, {}

local function scanTab(tab)
	local name, icon, canView = GetGuildBankTabInfo(tab)
	if not canView then
		return false
	end
	local items = {}
	for slot = 1, Bank.SLOTS do
		local link = GetGuildBankItemLink(tab, slot)
		if link then
			local _, count = GetGuildBankItemInfo(tab, slot)
			local itemString = link:match("(item:[%-%d:]+)")
			local id = itemString and tonumber(itemString:match("item:(%d+)"))
			if id then
				-- Keep the full link only when it says more than the ID (random suffixes, enchants).
				local plain = itemString:gsub(":+$", "")
				items[slot] = { id = id, count = count or 1, link = plain ~= "item:" .. id and plain or nil }
			end
		end
	end
	ns.guild.bank.tabs[tab] = {
		name = name and name ~= "" and name or ("Tab %d"):format(tab),
		icon = icon,
		t = GetServerTime(),
		by = ns.playerName,
		items = items,
	}
	return true
end

function Bank.Scan()
	if not open or not ns.guild then
		return
	end
	ns.guild.bank = ns.guild.bank or { tabs = {} }
	ns.guild.bank.money = GetGuildBankMoney()
	for tab = 1, GetNumGuildBankTabs() do
		if queue[tab] == "loaded" then
			scanTab(tab)
		end
	end
	ns.Changed()
end

-- Contents arrive one tab at a time, each followed by GUILDBANKBAGSLOTS_CHANGED.
local requested
local function requestNext()
	requested = nil
	for tab = 1, GetNumGuildBankTabs() do
		if not queue[tab] then
			local _, _, canView = GetGuildBankTabInfo(tab)
			if canView then
				queue[tab] = "asked"
				requested = tab
				QueryGuildBankTab(tab)
				return
			end
			queue[tab] = "hidden"
		end
	end
end

local function onOpen()
	if not ns.guild then
		return
	end
	open, queue = true, {}
	requestNext()
end

local function onClose()
	if not open then
		return
	end
	open = false
	Bank.ShareTabs()
end

ns.RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
	if kind == Enum.PlayerInteractionType.GuildBanker then
		onOpen()
	end
end)

ns.RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
	if kind == Enum.PlayerInteractionType.GuildBanker then
		onClose()
	end
end)

ns.RegisterEvent("GUILDBANKBAGSLOTS_CHANGED", function()
	if not open then
		return
	end
	ns.Debounce("bankscan", 0.4, function()
		if not open then
			return
		end
		if requested then
			queue[requested] = "loaded"
		end
		Bank.Scan()
		requestNext()
	end)
end)

ns.RegisterEvent("GUILDBANK_UPDATE_MONEY", function()
	if open and ns.guild and ns.guild.bank then
		ns.guild.bank.money = GetGuildBankMoney()
		ns.Changed()
	end
end)

function Bank.IsShared(tab)
	return ns.Setting("bankTabs")[tab] and true or false
end

-- Only tabs an officer ticked leave this computer.
function Bank.SharedTabs(newerThan)
	local tabs = {}
	for tab, data in pairs(ns.guild.bank and ns.guild.bank.tabs or {}) do
		if Bank.IsShared(tab) and data.t > (newerThan and newerThan[tab] or 0) then
			tabs[tab] = data
		end
	end
	return tabs
end

function Bank.ShareTabs()
	if not ns.IsOfficer() then
		return
	end
	local tabs = Bank.SharedTabs()
	if next(tabs) then
		ns.Comm.Share({ bank = { money = ns.guild.bank.money, tabs = tabs } }, true)
	end
end

function Bank.Merge(bank)
	if type(bank) ~= "table" or type(bank.tabs) ~= "table" then
		return false
	end
	local changed = false
	local mine = ns.guild.bank or { tabs = {} }
	for tab, data in pairs(bank.tabs) do
		tab = ns.ToInt(tab, 1, MAX_TABS)
		local time = type(data) == "table" and ns.ToInt(data.t, 1, GetServerTime() + 3600)
		if tab and time and type(data.items) == "table" and time > (mine.tabs[tab] and mine.tabs[tab].t or 0) then
			local items = {}
			for slot, item in pairs(data.items) do
				slot = ns.ToInt(slot, 1, Bank.SLOTS)
				local id = type(item) == "table" and ns.ToInt(item.id, 1)
				if slot and id then
					local link = type(item.link) == "string" and item.link:match("^item:[%-%d:]+$") or nil
					items[slot] = { id = id, count = ns.ToInt(item.count, 1) or 1, link = link }
				end
			end
			mine.tabs[tab] = { name = ns.CleanText(data.name, 40), icon = tonumber(data.icon), t = time, by = ns.CleanText(data.by, 40), items = items }
			mine.money = ns.ToInt(bank.money, 0) or mine.money
			changed = true
		end
	end
	if changed then
		ns.guild.bank = mine
	end
	return changed
end
