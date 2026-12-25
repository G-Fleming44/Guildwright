-- DKP as a ledger: every change is one entry that is never edited, and a balance is the
-- sum of a member's entries. Two officers can award points at the same time and both
-- entries survive when their addons sync, whatever order they arrive in.
--
-- Entry: { id, t = time, by = officer, k = kind, r = reason, item = itemID,
--          a = amount, m = { member keys } }            same amount for everyone
--    or  { ..., d = { [member key] = amount } }          different amounts (decay, import)
--    or  { id, t, by, k = "void", ref = entry id }       undoes another entry
local _, ns = ...

local DKP = {}
ns.DKP = DKP

local KINDS = { award = true, spend = true, adjust = true, decay = true, import = true, void = true }
local MAX = 10000000

local balances, voided
local function invalidate()
	balances, voided = nil, nil
end

local function add(key, amount, kind)
	local balance = balances[key]
	if not balance then
		balance = { now = 0, earned = 0, spent = 0 }
		balances[key] = balance
	end
	balance.now = balance.now + amount
	if kind == "spend" then
		balance.spent = balance.spent - amount
	elseif kind == "award" then
		balance.earned = balance.earned + amount
	end
end

local function compute()
	balances, voided = {}, {}
	if not ns.guild then
		return
	end
	for _, entry in pairs(ns.guild.ledger) do
		if entry.k == "void" then
			voided[entry.ref] = entry
		end
	end
	for id, entry in pairs(ns.guild.ledger) do
		if not voided[id] and entry.k ~= "void" then
			if entry.m then
				for _, key in ipairs(entry.m) do
					add(key, entry.a, entry.k)
				end
			else
				for key, amount in pairs(entry.d) do
					add(key, amount, entry.k)
				end
			end
		end
	end
end

local ZERO = { now = 0, earned = 0, spent = 0 }

function DKP.Get(key)
	if not balances then
		compute()
	end
	return balances[key] or ZERO
end

function DKP.Balance(key)
	return DKP.Get(key).now
end

function DKP.IsVoided(id)
	if not balances then
		compute()
	end
	return voided[id] ~= nil
end

-- Returns a cleaned copy of an entry from another player (or from us), or nil if it is malformed.
function DKP.Validate(entry)
	if type(entry) ~= "table" or type(entry.id) ~= "string" or #entry.id > 24 or not entry.id:match("^%x+$") then
		return nil
	end
	local time = ns.ToInt(entry.t, 1)
	if not time or time > GetServerTime() + 3600 or not KINDS[entry.k] then
		return nil
	end
	local clean = { id = entry.id, t = time, k = entry.k, by = ns.CleanText(entry.by, 40), r = ns.CleanText(entry.r, 120) }
	clean.item = ns.ToInt(entry.item, 1)
	if entry.k == "void" then
		if type(entry.ref) ~= "string" then
			return nil
		end
		clean.ref = entry.ref
		return clean
	end
	if type(entry.m) == "table" then
		clean.a = ns.ToInt(entry.a, -MAX, MAX)
		clean.m = {}
		local seen = {}
		for _, key in ipairs(entry.m) do
			if type(key) == "string" and not seen[key] then
				seen[key] = true
				clean.m[#clean.m + 1] = key
			end
		end
		if not clean.a or #clean.m == 0 then
			return nil
		end
	elseif type(entry.d) == "table" then
		clean.d = {}
		for key, amount in pairs(entry.d) do
			amount = ns.ToInt(amount, -MAX, MAX)
			if type(key) == "string" and amount then
				clean.d[key] = amount
			end
		end
		if next(clean.d) == nil then
			return nil
		end
	else
		return nil
	end
	return clean
end

-- Add an entry that arrived from an officer. Existing entries are never overwritten.
function DKP.Merge(entry)
	entry = DKP.Validate(entry)
	if not entry or ns.guild.ledger[entry.id] then
		return false
	end
	ns.guild.ledger[entry.id] = entry
	invalidate()
	return true
end

local function record(entry)
	if not ns.IsOfficer() then
		ns.Print("Only officers can change DKP.")
		return nil
	end
	entry.id = ns.NewID()
	entry.t = GetServerTime()
	entry.by = ns.playerName
	entry = DKP.Validate(entry)
	if not entry then
		return nil
	end
	ns.guild.ledger[entry.id] = entry
	invalidate()
	ns.Comm.Share({ ledger = { entry } })
	ns.Changed()
	return entry
end

function DKP.Award(keys, amount, reason, kind)
	amount = ns.ToInt(amount, -MAX, MAX)
	if not amount or amount == 0 or #keys == 0 then
		return nil
	end
	return record({ k = kind or "award", a = amount, m = keys, r = reason })
end

function DKP.Spend(key, cost, itemID, itemName)
	cost = ns.ToInt(cost, 0, MAX)
	if not cost then
		return nil
	end
	return record({ k = "spend", a = -cost, m = { key }, item = itemID, r = itemName })
end

-- Take a percentage off every positive balance. Amounts are fixed now, so an award that
-- syncs in late is not decayed retroactively.
function DKP.Decay(percent)
	percent = tonumber(percent)
	if not percent or percent <= 0 or percent > 100 then
		return nil
	end
	compute()
	local changes = {}
	for key, balance in pairs(balances) do
		local loss = math.floor(balance.now * percent / 100 + 0.5)
		if loss > 0 then
			changes[key] = -loss
		end
	end
	if next(changes) == nil then
		return nil
	end
	return record({ k = "decay", d = changes, r = ("%s%% decay"):format(percent) })
end

function DKP.Undo(id)
	if ns.guild.ledger[id] and ns.guild.ledger[id].k ~= "void" and not DKP.IsVoided(id) then
		return record({ k = "void", ref = id })
	end
end

-- "Name, 120" per line, as exported by most DKP addons and spreadsheets. Sets each listed
-- member to that balance. Returns the changes, how many matched, and the names that didn't.
function DKP.ParseImport(text)
	local changes, matched, unknown, seen = {}, 0, {}, {}
	for line in (text or ""):gmatch("[^\r\n]+") do
		line = line:gsub('"', "")
		local name, amount = line:match("^%s*(.-)%s*[,;\t]%s*(%-?[%d%.]+)")
		if name and name ~= "" then
			local value = ns.ToInt(amount, -MAX, MAX)
			local member = ns.Roster.Find(name)
			if member and value and not seen[member.key] then
				seen[member.key] = true
				matched = matched + 1
				local delta = value - DKP.Balance(member.key)
				if delta ~= 0 then
					changes[member.key] = delta
				end
			elseif not member then
				unknown[#unknown + 1] = ns.CleanText(name, 40)
			end
		end
	end
	return changes, matched, unknown
end

function DKP.Import(changes)
	if next(changes) == nil then
		return nil
	end
	return record({ k = "import", d = changes, r = "Imported balances" })
end

function DKP.Export()
	local lines = {}
	for _, member in ipairs(ns.Roster.list) do
		local balance = DKP.Get(member.key)
		lines[#lines + 1] = ("%s,%d,%d,%d"):format(member.name, balance.now, balance.earned, balance.spent)
	end
	table.sort(lines)
	table.insert(lines, 1, "Name,DKP,Earned,Spent")
	return table.concat(lines, "\n")
end

-- Newest first, optionally for one member only.
function DKP.History(key)
	local list = {}
	for id, entry in pairs(ns.guild and ns.guild.ledger or {}) do
		if entry.k ~= "void" then
			local amount, count = nil, 0
			if entry.m then
				count = #entry.m
				amount = entry.a
				if key then
					amount = nil
					for _, other in ipairs(entry.m) do
						if other == key then
							amount = entry.a
						end
					end
				end
			else
				for _ in pairs(entry.d) do
					count = count + 1
				end
				if key then
					amount = entry.d[key]
				end
			end
			if not key or amount then
				list[#list + 1] = { id = id, entry = entry, amount = amount, count = count, voided = DKP.IsVoided(id) }
			end
		end
	end
	table.sort(list, function(a, b)
		if a.entry.t ~= b.entry.t then
			return a.entry.t > b.entry.t
		end
		return a.id > b.id
	end)
	return list
end

ns.On("GUILD_SELECTED", invalidate)
