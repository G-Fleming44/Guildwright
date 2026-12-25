-- Keeps guildmates' copies in step over the guild's hidden addon channel.
--
-- Everyone says hello at login with a digest of what they already have; one online officer
-- answers with whatever is missing. Trust follows the guild roster: raids, DKP, reserves,
-- attendance, loot, settings and bank tabs are only accepted from officers, and a member can only sign up
-- themselves and share their own professions. The sender's name comes from the server, so it can't be faked.
local _, ns = ...

local Comm = {}
ns.Comm = Comm

local PREFIX = "Guildwright"
local CHUNK = 230 -- 255 bytes per message, minus our header
local PROTOCOL = 1

-- ---------------------------------------------------------------- packing

local function pack(data)
	return C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(C_EncodingUtil.SerializeCBOR(data), Enum.CompressionMethod.Deflate))
end

local function unpackMessage(text)
	local ok, data = pcall(function()
		local packed = C_EncodingUtil.DecodeBase64(text)
		local raw = packed and C_EncodingUtil.DecompressString(packed, Enum.CompressionMethod.Deflate)
		return raw and C_EncodingUtil.DeserializeCBOR(raw)
	end)
	return ok and type(data) == "table" and data or nil
end

-- ---------------------------------------------------------------- sending

-- The server allows a burst of about ten messages per prefix and then one per second.
local urgent, bulk = {}, {}
local tokens, lastRefill = 8, 0
local ticker

local function canSend()
	return IsInGuild() and not C_ChatInfo.InChatMessagingLockdown()
end

local function pump()
	local now = GetTime()
	tokens = math.min(8, tokens + (now - lastRefill) / 1.1)
	lastRefill = now
	if not IsInGuild() then
		wipe(urgent)
		wipe(bulk)
	end
	while tokens >= 1 and canSend() do
		local queue = urgent[1] and urgent or bulk
		local message = queue[1]
		if not message then
			break
		end
		tokens = tokens - 1
		local result = C_ChatInfo.SendAddonMessage(PREFIX, message, "GUILD")
		local codes = Enum.SendAddonMessageResult
		if result == codes.AddonMessageThrottle or result == codes.ChannelThrottle or result == codes.AddOnMessageLockdown then
			tokens = -2 -- keep the message and try again in a few seconds
			break
		end
		table.remove(queue, 1)
	end
	if not urgent[1] and not bulk[1] and ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local counter = 0
local function send(data, isBulk)
	if not IsInGuild() then
		return
	end
	data.v = PROTOCOL
	local text = pack(data)
	counter = (counter + 1) % 4096
	local id = ("%x"):format(counter)
	local parts = math.ceil(#text / CHUNK)
	-- A long message never blocks a short one, but one message's parts stay in order.
	local queue = (isBulk or parts > 4) and bulk or urgent
	for part = 1, parts do
		queue[#queue + 1] = ("%s:%d:%d:%s"):format(id, part, parts, text:sub((part - 1) * CHUNK + 1, part * CHUNK))
	end
	if not ticker then
		ticker = C_Timer.NewTicker(0.5, pump)
	end
	pump()
end

function Comm.Pending()
	return #urgent + #bulk
end

-- Send changed records to everyone online.
function Comm.Share(records, isBulk)
	send({ k = "data", d = records }, isBulk)
end

-- ---------------------------------------------------------------- digests

local function signupHash(raidID)
	local sum, count = 0, 0
	for key, signup in pairs(ns.guild.signups[raidID] or {}) do
		sum = (sum + ns.Hash(key .. signup.t)) % 2147483647
		count = count + 1
	end
	return count .. "." .. sum
end

-- Records are compared in groups, so only the groups that differ are sent. each(add) calls add(group, text)
-- for every record; the result is { [group] = "count.sum" }.
local function groupDigest(each)
	local groups = {}
	each(function(group, text)
		local digest = groups[group] or { 0, 0 }
		groups[group] = digest
		digest[1] = digest[1] + 1
		digest[2] = (digest[2] + ns.Hash(text)) % 2147483647
	end)
	for group, digest in pairs(groups) do
		groups[group] = digest[1] .. "." .. digest[2]
	end
	return groups
end

local function weekOf(time)
	return tostring(math.floor(time / ns.WEEK))
end

local function ledgerDigest()
	return groupDigest(function(add)
		for id, entry in pairs(ns.guild.ledger) do
			add(weekOf(entry.t), id)
		end
	end)
end

local function attendanceDigest()
	return groupDigest(function(add)
		ns.Attendance.Each(function(id, record)
			for key, revision in pairs(record.p) do
				add(weekOf(record.t), id .. key .. revision)
			end
		end)
	end)
end

local function lootDigest()
	return groupDigest(function(add)
		for id, entry in pairs(ns.guild.loot) do
			add(weekOf(entry.t), id .. entry.v)
		end
	end)
end

local function professionGroup(key)
	return tostring(ns.Hash(key) % 8)
end

-- Only current members: everyone has the same list of those.
local function professionDigest()
	return groupDigest(function(add)
		for key, record in pairs(ns.guild.professions) do
			if ns.Roster.byKey[key] then
				add(professionGroup(key), key .. record.t)
			end
		end
	end)
end

local function isRecent(raid)
	return raid.t > GetServerTime() - 14 * ns.DAY
end

local function digest()
	local guild = ns.guild
	local result = {
		p = guild.perm.rev, s = guild.settings.rev, r = {}, u = {}, q = {}, b = {},
		l = ledgerDigest(), a = attendanceDigest(), o = lootDigest(), f = professionDigest(),
	}
	for id, raid in pairs(guild.raids) do
		if isRecent(raid) then
			result.r[id] = raid.rev
			result.u[id] = signupHash(id)
			local reserves = guild.reserves[id]
			if reserves and not reserves.hidden then
				result.q[id] = reserves.rev
			end
		end
	end
	for tab, data in pairs(guild.bank and guild.bank.tabs or {}) do
		result.b[tostring(tab)] = data.t
	end
	return result
end

-- What we have that the owner of this digest lacks.
local function missingFrom(theirs)
	local guild, records, any = ns.guild, {}, false
	local function put(kind, key, value)
		records[kind] = records[kind] or {}
		if key then
			records[kind][key] = value
		else
			table.insert(records[kind], value)
		end
		any = true
	end
	if guild.perm.rev > (theirs.p or 0) then
		records.perm = guild.perm
		any = true
	end
	if guild.settings.rev > (theirs.s or 0) then
		records.settings = guild.settings
		any = true
	end
	for id, raid in pairs(guild.raids) do
		if isRecent(raid) then
			if raid.rev > (theirs.r[id] or 0) then
				put("raids", nil, raid)
			end
			if guild.signups[id] and signupHash(id) ~= theirs.u[id] then
				put("signups", id, guild.signups[id])
			end
			local reserves = guild.reserves[id]
			if reserves and not reserves.hidden and reserves.rev > (theirs.q[id] or 0) then
				put("reserves", id, reserves)
			end
		end
	end
	local weeks = ledgerDigest()
	for _, entry in pairs(guild.ledger) do
		local week = weekOf(entry.t)
		if weeks[week] ~= theirs.l[week] then
			put("ledger", nil, entry)
		end
	end
	weeks = attendanceDigest()
	ns.Attendance.Each(function(id, record)
		local week = weekOf(record.t)
		if weeks[week] ~= theirs.a[week] then
			put("attendance", id, record)
		end
	end)
	weeks = lootDigest()
	for _, entry in pairs(guild.loot) do
		local week = weekOf(entry.t)
		if weeks[week] ~= theirs.o[week] then
			put("loot", nil, entry)
		end
	end
	local groups = professionDigest()
	for key, record in pairs(guild.professions) do
		local group = professionGroup(key)
		if ns.Roster.byKey[key] and groups[group] ~= theirs.f[group] then
			put("professions", key, record)
		end
	end
	if ns.IsOfficer() then
		local known = {}
		for tab, time in pairs(theirs.b) do
			known[tonumber(tab) or 0] = tonumber(time)
		end
		local tabs = ns.Bank.SharedTabs(known)
		if next(tabs) then
			records.bank = { money = guild.bank.money, tabs = tabs }
			any = true
		end
	end
	return any and records or nil
end

local function hasNews(theirs)
	local mine = digest()
	if (theirs.p or 0) > mine.p or (theirs.s or 0) > mine.s then
		return true
	end
	for id, rev in pairs(theirs.r) do
		if rev > (mine.r[id] or 0) and not (ns.guild.raids[id] and not isRecent(ns.guild.raids[id])) then
			return true
		end
	end
	for id, rev in pairs(theirs.q) do
		if rev > (mine.q[id] or 0) then
			return true
		end
	end
	for _, field in ipairs({ "l", "u", "a", "o", "f" }) do
		for group, value in pairs(theirs[field]) do
			if mine[field][group] ~= value then
				return true
			end
		end
	end
	return false
end

local function cleanDigest(value)
	if type(value) ~= "table" then
		return nil
	end
	for _, field in ipairs({ "a", "o", "f" }) do
		value[field] = value[field] or {} -- 1.3.0 doesn't have these
	end
	for _, field in ipairs({ "r", "u", "q", "b", "l", "a", "o", "f" }) do
		if type(value[field]) ~= "table" then
			return nil
		end
	end
	for _, field in ipairs({ "r", "q" }) do
		for id, rev in pairs(value[field]) do
			if type(rev) ~= "number" then
				value[field][id] = nil
			end
		end
	end
	value.p, value.s = tonumber(value.p) or 0, tonumber(value.s) or 0
	return value
end

-- ---------------------------------------------------------------- conversation

local lastHello = 0

function Comm.SayHello(force)
	if not ns.guild or not ns.Roster.ready or (not force and GetTime() - lastHello < 30) then
		return
	end
	lastHello = GetTime()
	send({ k = "hello", d = digest() })
end

local answers = {} -- [sender key] = { digest = ..., token = ... } answers we intend to give
local askedAbout = {} -- how often another player's digest made us say hello again

local function digestToken(value)
	local parts = { value.p, value.s }
	for _, field in ipairs({ "r", "u", "q", "l", "a", "o", "f" }) do
		local keys = {}
		for id in pairs(value[field]) do
			keys[#keys + 1] = tostring(id)
		end
		table.sort(keys)
		for _, id in ipairs(keys) do
			parts[#parts + 1] = id .. "=" .. tostring(value[field][id])
		end
	end
	return ns.Hash(table.concat(parts, ";"))
end

local function onHello(sender, theirs)
	theirs = cleanDigest(theirs)
	if not theirs then
		return
	end
	local officerSender = ns.Roster.IsOfficerRank(sender.rankIndex)

	-- One officer answers. The random wait lets the others see that and stand down.
	if ns.IsOfficer() and missingFrom(theirs) then
		answers[sender.key] = theirs
		C_Timer.After(1 + math.random() * 4, function()
			if answers[sender.key] ~= theirs or not ns.guild then
				return
			end
			answers[sender.key] = nil
			local records = missingFrom(theirs)
			if records then
				send({ k = "claim", to = sender.key, h = digestToken(digest()) })
				Comm.Share(records, true)
			end
		end)
	end

	if officerSender then
		-- An officer may have missed our sign-up while they were offline.
		local me = ns.Roster.Me()
		local mine
		for id, raid in pairs(ns.guild.raids) do
			local signup = me and raid.t > GetServerTime() and ns.Raids.Signups(id)[me.key]
			if signup and theirs.u[id] ~= signupHash(id) then
				mine = mine or {}
				mine[id] = { [me.key] = signup }
			end
		end
		-- The same goes for our professions.
		local professions = me and ns.guild.professions[me.key]
		local group = professions and professionGroup(me.key)
		if group and professionDigest()[group] ~= theirs.f[group] then
			professions = { [me.key] = professions }
		else
			professions = nil
		end
		if (mine or professions) and not ns.IsOfficer() then
			C_Timer.After(2 + math.random() * 10, function()
				Comm.Share({ signups = mine, professions = professions })
			end)
		end
		-- The officer knows things we don't: ask, but give up if asking doesn't help.
		if hasNews(theirs) then
			local token = digestToken(theirs)
			askedAbout[token] = (askedAbout[token] or 0) + 1
			if askedAbout[token] <= 2 then
				ns.Debounce("hello", 6 + math.random() * 10, function()
					Comm.SayHello()
				end)
			end
		end
	end
end

local function onClaim(sender, message)
	-- Same data as ours: no need to answer too. Different data: we may still have more.
	if ns.Roster.IsOfficerRank(sender.rankIndex) and answers[message.to] and message.h == digestToken(digest()) then
		answers[message.to] = nil
	end
end

function Comm.CleanSettings(settings)
	local clean = { rev = ns.ToInt(settings.rev, 1, GetServerTime() + 3600), bankTabs = {} }
	if not clean.rev then
		return nil
	end
	clean.loot = settings.loot == "sr" and "sr" or "dkp"
	for _, key in ipairs({ "onTime", "boss", "finish", "decay" }) do
		clean[key] = ns.ToInt(settings[key], 0, key == "decay" and 100 or 100000)
	end
	clean.minBid = ns.ToInt(settings.minBid, 1, 100000)
	clean.bidTime = ns.ToInt(settings.bidTime, 10, 600)
	for tab, shared in pairs(type(settings.bankTabs) == "table" and settings.bankTabs or {}) do
		tab = ns.ToInt(tab, 1, 8)
		if tab and shared then
			clean.bankTabs[tab] = true
		end
	end
	return clean
end

local function onData(sender, records)
	if type(records) ~= "table" then
		return
	end
	local officer = ns.Roster.IsOfficerRank(sender.rankIndex)
	local guild, changed = ns.guild, false
	local perm = records.perm
	if type(perm) == "table" and officer then
		local rev, rank = ns.ToInt(perm.rev, 1, GetServerTime() + 3600), ns.ToInt(perm.officer, 0, 9)
		if rev and rank and rev > guild.perm.rev then
			guild.perm = { rev = rev, officer = rank }
			changed = true
		end
	end
	if officer then
		if type(records.settings) == "table" then
			local settings = Comm.CleanSettings(records.settings)
			if settings and settings.rev > guild.settings.rev then
				guild.settings = settings
				changed = true
			end
		end
		for _, raid in pairs(type(records.raids) == "table" and records.raids or {}) do
			changed = ns.Raids.Merge(raid) or changed
		end
		for id, reserves in pairs(type(records.reserves) == "table" and records.reserves or {}) do
			changed = ns.SoftRes.Merge(id, reserves) or changed
		end
		for _, entry in pairs(type(records.ledger) == "table" and records.ledger or {}) do
			changed = ns.DKP.Merge(entry) or changed
		end
		for id, record in pairs(type(records.attendance) == "table" and records.attendance or {}) do
			changed = ns.Attendance.Merge(id, record) or changed
		end
		for _, entry in pairs(type(records.loot) == "table" and records.loot or {}) do
			changed = ns.Loot.Merge(entry) or changed
		end
		if records.bank then
			changed = ns.Bank.Merge(records.bank) or changed
		end
	end
	for key, record in pairs(type(records.professions) == "table" and records.professions or {}) do
		if officer or key == sender.key then
			changed = ns.Professions.Merge(key, record) or changed
		end
	end
	for id, signups in pairs(type(records.signups) == "table" and records.signups or {}) do
		local raid = guild.raids[id]
		for key, signup in pairs(type(signups) == "table" and signups or {}) do
			-- Members speak for themselves, and only while sign-ups are open.
			local own = key == sender.key and raid and (raid.state == "open" or (tonumber(type(signup) == "table" and signup.t) or math.huge) <= raid.rev)
			if officer or own then
				changed = ns.Raids.MergeSignup(id, key, signup) or changed
			end
		end
	end
	if changed then
		ns.Changed()
	end
end

-- ---------------------------------------------------------------- receiving

local incoming = {}

local function onMessage(sender, text)
	local message = unpackMessage(text)
	if not message or not ns.guild then
		return
	end
	if message.v ~= PROTOCOL then
		if (tonumber(message.v) or 0) > PROTOCOL and not Comm.warnedVersion then
			Comm.warnedVersion = true
			ns.Print("A guildmate has a newer version of this addon. Update yours to keep syncing.")
		end
		return
	end
	if message.k == "hello" then
		onHello(sender, message.d)
	elseif message.k == "claim" then
		onClaim(sender, message)
	elseif message.k == "data" then
		onData(sender, message.d)
	end
end

ns.RegisterEvent("CHAT_MSG_ADDON", function(prefix, text, channel, senderName)
	if ns.IsSecret(prefix) or prefix ~= PREFIX or ns.IsSecret(text) or ns.IsSecret(senderName) or channel ~= "GUILD" then
		return
	end
	if not ns.guild or not ns.Roster.ready then
		return
	end
	local sender = ns.Roster.Find(senderName)
	if not sender or sender.key == ns.playerGUID or sender.name == ns.playerName then
		return
	end
	local id, part, parts, body = text:match("^(%x+):(%d+):(%d+):(.*)$")
	part, parts = tonumber(part), tonumber(parts)
	if not id or parts < 1 or parts > 5000 or part < 1 or part > parts then
		return
	end
	if parts == 1 then
		onMessage(sender, body)
		return
	end
	local key = sender.key .. ":" .. id
	local buffer = incoming[key]
	if not buffer or buffer.parts ~= parts or part == 1 then
		buffer = { parts = parts, count = 0 }
		incoming[key] = buffer
	end
	if not buffer[part] then
		buffer[part] = body
		buffer.count = buffer.count + 1
	end
	buffer.time = GetTime()
	if buffer.count == parts then
		incoming[key] = nil
		onMessage(sender, table.concat(buffer, "", 1, parts))
	end
	for other, old in pairs(incoming) do
		if GetTime() - old.time > 600 then
			incoming[other] = nil
		end
	end
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end)

ns.On("ROSTER_READY", function()
	C_Timer.After(3 + math.random() * 5, function()
		Comm.SayHello()
	end)
end)

-- ---------------------------------------------------------------- guild settings

function Comm.SaveSetting(key, value)
	if not ns.IsOfficer() then
		return
	end
	local settings = {}
	for name in pairs(ns.DEFAULT_SETTINGS) do
		settings[name] = ns.Setting(name)
	end
	settings[key] = value
	settings.rev = math.max(GetServerTime(), ns.guild.settings.rev + 1)
	ns.guild.settings = Comm.CleanSettings(settings)
	Comm.Share({ settings = ns.guild.settings })
	ns.Changed()
end

function Comm.SaveOfficerRank(rankIndex)
	if not ns.IsGuildMaster() then
		return
	end
	ns.guild.perm = { rev = math.max(GetServerTime(), ns.guild.perm.rev + 1), officer = rankIndex }
	Comm.Share({ perm = ns.guild.perm })
	ns.Changed()
end
