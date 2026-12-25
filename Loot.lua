-- Who got which epic, for guilds that use soft reserves. DKP guilds have the DKP log for this.
--
-- Entry: { id = raid id .. hash, v = revision, t = time, m = member key, i = item ID, s = item string when
--          it says more than the ID, r = raid title, by = officer, sr = it was reserved, x = removed }
local _, ns = ...

local Loot = {}
ns.Loot = Loot

local EPIC = 4

function Loot.Validate(entry)
	if type(entry) ~= "table" or type(entry.id) ~= "string" or #entry.id > 32 or not entry.id:match("^%x+$") then
		return nil
	end
	local limit = GetServerTime() + 3600
	local time, revision, item = ns.ToInt(entry.t, 1, limit), ns.ToInt(entry.v, 1, limit), ns.ToInt(entry.i, 1)
	if not time or not revision or not item or type(entry.m) ~= "string" then
		return nil
	end
	return {
		id = entry.id,
		v = revision,
		t = time,
		m = entry.m,
		i = item,
		s = type(entry.s) == "string" and entry.s:match("^item:[%-%d:]+$") or nil,
		r = ns.CleanText(entry.r, 60),
		by = ns.CleanText(entry.by, 40),
		sr = entry.sr and true or nil,
		x = entry.x and true or nil,
	}
end

-- Newest version wins.
function Loot.Merge(entry)
	entry = Loot.Validate(entry)
	local mine = entry and ns.guild.loot[entry.id]
	if not entry or (mine and mine.v >= entry.v) then
		return false
	end
	ns.guild.loot[entry.id] = entry
	return true
end

local function save(entry)
	if Loot.Merge(entry) then
		ns.Comm.Share({ loot = { ns.guild.loot[entry.id] } })
		ns.Changed()
	end
end

-- Newest first, optionally for one member only.
function Loot.List(key)
	local list = {}
	for _, entry in pairs(ns.guild and ns.guild.loot or {}) do
		if not entry.x and (not key or entry.m == key) then
			list[#list + 1] = entry
		end
	end
	table.sort(list, function(a, b)
		if a.t ~= b.t then
			return a.t > b.t
		end
		return a.id > b.id
	end)
	return list
end

local function wasReserved(raidID, key, item)
	local index = ns.SoftRes.Index(raidID)
	local reserve = index and index.byMember[key]
	for _, id in ipairs(reserve and reserve.i or {}) do
		if id == item then
			return true
		end
	end
	return nil
end

-- Officers can correct an item that was traded on (a new owner) or doesn't belong here (removed).
function Loot.Change(id, owner, removed)
	local old = ns.guild.loot[id]
	if not old or not ns.IsOfficer() then
		return
	end
	local entry = {}
	for key, value in pairs(old) do
		entry[key] = value
	end
	entry.v = math.max(GetServerTime(), old.v + 1)
	entry.by = ns.playerName
	entry.x = removed
	if owner then
		entry.m = owner
		entry.sr = wasReserved(id:sub(1, -9), owner, old.i)
	end
	save(entry)
end

function Loot.Export()
	local lines = { "Date,Player,Item,ItemID,Raid,Reserved" }
	local function quoted(text)
		return '"' .. text:gsub('"', '""') .. '"'
	end
	for _, entry in ipairs(Loot.List()) do
		lines[#lines + 1] = ("%s,%s,%s,%d,%s,%s"):format(date("%Y-%m-%d %H:%M", entry.t), quoted((ns.Roster.Name(entry.m))),
			quoted((ns.UI.ItemName(entry.i))), entry.i, quoted(entry.r), entry.sr and "yes" or "no")
	end
	return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------- recording

-- Turns the client's own text, such as "%s receives loot: %s.", into a pattern that reads it back.
-- Item rolls and other messages share this chat event, so anything that doesn't fit is ignored.
local function reader(text)
	local function literal(part)
		return (part:gsub("%p", "%%%0"))
	end
	local pattern, position = "^", 1
	for before, kind, after in text:gmatch("(.-)%%%d*%$?([sd])()") do
		pattern = pattern .. literal(before) .. (kind == "d" and "%d+" or "(.-)")
		position = after
	end
	return pattern .. literal(text:sub(position)) .. "$"
end

local mine, others

-- Returns the item link, and the name of the player who got it (nil for ourselves).
local function read(text)
	if not mine then
		mine = { reader(_G.LOOT_ITEM_SELF_MULTIPLE), reader(_G.LOOT_ITEM_SELF) }
		others = { reader(_G.LOOT_ITEM_MULTIPLE), reader(_G.LOOT_ITEM) }
	end
	for _, pattern in ipairs(mine) do
		local link = text:match(pattern)
		if link then
			return link
		end
	end
	for _, pattern in ipairs(others) do
		local name, link = text:match(pattern)
		if name then
			return link, name
		end
	end
end

local function quality(link, itemID)
	local known = C_Item.GetItemQualityByID(itemID)
	if known then
		return known
	end
	-- Not loaded yet: the link's own colour says it too.
	return tonumber(link:match("|cnIQ(%d)")) or link:find("|cffa335ee", 1, true) and EPIC or link:find("|cffff8000", 1, true) and EPIC + 1 or 0
end

local seen = {} -- how often a player got the same item in the same raid

ns.RegisterEvent("CHAT_MSG_LOOT", function(text, _, _, _, _, _, _, _, _, _, _, guid)
	if ns.IsSecret(text) or not ns.guild or ns.UsesDKP() or not ns.IsOfficer() then
		return
	end
	local link, name = read(text)
	local itemString = link and link:match("(item:%d[%-%d:]*)")
	local itemID = itemString and tonumber(itemString:match("item:(%d+)"))
	local raid = itemID and ns.Raids.Running(3600)
	if not raid then
		return
	end
	local member
	if name then
		member = ns.Roster.FindInGroup(name) or (type(guid) == "string" and not ns.IsSecret(guid) and ns.Roster.byKey[guid]) or nil
	else
		member = ns.Roster.Me()
	end
	if not member then
		return
	end
	-- Every officer in the raid sees the same drop and gives it the same ID, so it is only logged once.
	local what = raid.id .. itemID .. member.key
	seen[what] = (seen[what] or 0) + 1
	local id = raid.id .. ("%08x"):format(ns.Hash(what .. seen[what]))
	local plain = itemString:gsub(":+$", "")
	local guild, now = ns.guild, GetServerTime()
	C_Item.RequestLoadItemDataByID(itemID)
	C_Timer.After(1 + math.random() * 4, function()
		if ns.guild ~= guild or guild.loot[id] or quality(link, itemID) < EPIC then
			return
		end
		save({
			id = id,
			v = 1,
			t = now,
			m = member.key,
			i = itemID,
			s = plain ~= "item:" .. itemID and plain or nil,
			r = raid.title,
			by = ns.playerName,
			sr = wasReserved(raid.id, member.key, itemID),
		})
	end)
end)
