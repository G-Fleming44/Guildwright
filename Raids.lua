-- Raids on the calendar and who signed up for them.
--
-- Raid:    { id, rev, by, title, inst, t = start, size, tanks, healers, note, url, state }
-- Sign-up: { n = name, c = class, r = role, s = status, t = changed }
local _, ns = ...

local Raids = {}
ns.Raids = Raids

-- Raids open in WoW Forever as of December 2026. "Custom" covers anything added later.
Raids.INSTANCES = {
	{ id = "barrow", name = "Barrow Deeps", size = 10, tanks = 2, healers = 2, color = { 0.47, 0.67, 0.42 } },
	{ id = "hyjal", name = "Hyjal Summit", size = 20, tanks = 2, healers = 5, color = { 0.36, 0.62, 0.78 } },
	{ id = "onyxia", name = "Onyxia's Lair", size = 40, tanks = 3, healers = 10, color = { 0.80, 0.42, 0.30 } },
	{ id = "custom", name = "Other event", size = 40, tanks = 2, healers = 8, color = { 0.66, 0.55, 0.80 } },
}

Raids.ROLES = { T = "Tank", H = "Healer", D = "Damage" }
Raids.ROLE_ORDER = { T = 1, H = 2, D = 3 }
Raids.STATUSES = { ["in"] = "Signed up", maybe = "Tentative", bench = "Bench", out = "Can't come" }
Raids.STATUS_ORDER = { ["in"] = 1, maybe = 2, bench = 3, out = 4 }

local KEEP = 90 * ns.DAY

function Raids.Instance(id)
	for _, instance in ipairs(Raids.INSTANCES) do
		if instance.id == id then
			return instance
		end
	end
	return Raids.INSTANCES[#Raids.INSTANCES]
end

function Raids.Get(id)
	local raid = ns.guild and id and ns.guild.raids[id]
	return raid and raid.state ~= "deleted" and raid or nil
end

-- All raids, soonest first.
function Raids.List()
	local list = {}
	for _, raid in pairs(ns.guild and ns.guild.raids or {}) do
		if raid.state ~= "deleted" then
			list[#list + 1] = raid
		end
	end
	table.sort(list, function(a, b)
		if a.t ~= b.t then
			return a.t < b.t
		end
		return a.id < b.id
	end)
	return list
end

-- The raid being played now, or else the next one. A raid counts as current for 8 hours.
function Raids.Current()
	local now = GetServerTime()
	for _, raid in ipairs(Raids.List()) do
		if raid.t + 8 * 3600 > now and raid.state ~= "cancelled" then
			return raid
		end
	end
end

-- The scheduled raid this group is doing: it has started (or will within "early" seconds) and is mostly
-- guild members. With two raids at once, it's the one more of this group signed up for.
function Raids.Running(early)
	local inside, kind = IsInInstance()
	if not IsInGroup() or (inside and (kind == "pvp" or kind == "arena")) then
		return nil
	end
	local keys, strangers = ns.Roster.InGroup()
	if strangers > #keys then
		return nil
	end
	local now, best, most = GetServerTime(), nil, -1
	for _, raid in ipairs(Raids.List()) do
		local current = raid.t - (early or 0) <= now and raid.t + 8 * 3600 > now and raid.state ~= "cancelled"
		-- A dungeon group after the raid isn't the raid.
		if current and (raid.size <= 5 or (IsInRaid() and not (inside and kind == "party"))) then
			local count = 0
			for _, key in ipairs(keys) do
				local signup = Raids.Signups(raid.id)[key]
				if signup and not signup.x and signup.s ~= "out" then
					count = count + 1
				end
			end
			if count >= most then
				best, most = raid, count
			end
		end
	end
	return best
end

local STATES = { open = true, locked = true, cancelled = true, deleted = true }

function Raids.Validate(raid)
	if type(raid) ~= "table" or type(raid.id) ~= "string" or not raid.id:match("^%x+$") or #raid.id > 24 then
		return nil
	end
	local now = GetServerTime()
	local rev, start = ns.ToInt(raid.rev, 1), ns.ToInt(raid.t, 1)
	if not rev or rev > now + 3600 or not start or start < now - KEEP or start > now + 400 * ns.DAY or not STATES[raid.state] then
		return nil
	end
	local instance = Raids.Instance(raid.inst)
	local title = ns.CleanText(raid.title, 60)
	return {
		id = raid.id,
		rev = rev,
		t = start,
		by = ns.CleanText(raid.by, 40),
		title = title ~= "" and title or instance.name,
		inst = instance.id,
		size = ns.ToInt(raid.size, 1, 40) or instance.size,
		tanks = ns.ToInt(raid.tanks, 0, 40) or instance.tanks,
		healers = ns.ToInt(raid.healers, 0, 40) or instance.healers,
		note = ns.CleanText(raid.note, 200),
		url = ns.CleanText(raid.url, 80),
		state = raid.state,
	}
end

function Raids.ValidateSignup(signup)
	if type(signup) ~= "table" or not Raids.ROLES[signup.r] or not Raids.STATUSES[signup.s] then
		return nil
	end
	local time = ns.ToInt(signup.t, 1)
	if not time or time > GetServerTime() + 3600 then
		return nil
	end
	local class = type(signup.c) == "string" and signup.c:match("^%u+$") or nil
	return { n = ns.CleanText(signup.n, 40), c = class, r = signup.r, s = signup.s, t = time, x = signup.x and true or nil }
end

-- Newest version wins.
function Raids.Merge(raid)
	raid = Raids.Validate(raid)
	if not raid then
		return false
	end
	local mine = ns.guild.raids[raid.id]
	if mine and mine.rev >= raid.rev then
		return false
	end
	ns.guild.raids[raid.id] = raid
	return true
end

function Raids.MergeSignup(raidID, key, signup)
	signup = Raids.ValidateSignup(signup)
	if not signup or type(key) ~= "string" or not ns.guild.raids[raidID] then
		return false
	end
	local signups = ns.guild.signups[raidID]
	if not signups then
		signups = {}
		ns.guild.signups[raidID] = signups
	end
	if signups[key] and signups[key].t >= signup.t then
		return false
	end
	signups[key] = signup
	return true
end

local function nextRevision(old)
	return math.max(GetServerTime(), (old or 0) + 1)
end

-- Create a raid (no id) or change one.
function Raids.Save(fields)
	if not ns.IsOfficer() then
		ns.Print("Only officers can create or change raids.")
		return nil
	end
	local old = fields.id and ns.guild.raids[fields.id]
	local raid = {}
	for key, value in pairs(old or {}) do
		raid[key] = value
	end
	for key, value in pairs(fields) do
		raid[key] = value
	end
	raid.id = raid.id or ns.NewID()
	raid.rev = nextRevision(old and old.rev)
	raid.by = raid.by or ns.playerName
	raid.state = raid.state or "open"
	raid = Raids.Validate(raid)
	if not raid then
		return nil
	end
	ns.guild.raids[raid.id] = raid
	ns.Comm.Share({ raids = { raid } })
	ns.Changed()
	return raid
end

function Raids.Signups(raidID)
	return ns.guild and ns.guild.signups[raidID] or {}
end

function Raids.MySignup(raidID)
	local me = ns.Roster.Me()
	local signup = me and Raids.Signups(raidID)[me.key]
	return signup and not signup.x and signup or nil
end

local function setSignup(raid, key, name, class, role, status, removed)
	local old = Raids.Signups(raid.id)[key]
	local signup = {
		n = name,
		c = class,
		r = role or old and old.r or "D",
		s = status or old and old.s or "in",
		t = nextRevision(old and old.t),
		x = removed or nil,
	}
	if Raids.MergeSignup(raid.id, key, signup) then
		ns.Comm.Share({ signups = { [raid.id] = { [key] = signup } } })
		ns.Changed()
		return true
	end
	return false
end

function Raids.SignUp(raidID, role, status)
	local raid, me = Raids.Get(raidID), ns.Roster.Me()
	if not raid or not me then
		return false
	end
	if raid.state ~= "open" then
		ns.Print("Sign-ups for this raid are closed.")
		return false
	end
	return setSignup(raid, me.key, me.name, me.class, role, status)
end

-- Officers can add, move, bench or remove anyone, also after sign-ups are locked.
function Raids.SetMember(raidID, key, role, status, removed)
	local raid = Raids.Get(raidID)
	if not raid or not ns.IsOfficer() then
		return false
	end
	local name, class = ns.Roster.Name(key)
	return setSignup(raid, key, name, class, role, status, removed)
end

function Raids.Count(raidID)
	local count = { T = 0, H = 0, D = 0, total = 0, maybe = 0, bench = 0, out = 0 }
	for _, signup in pairs(Raids.Signups(raidID)) do
		if not signup.x then
			if signup.s == "in" then
				count[signup.r] = count[signup.r] + 1
				count.total = count.total + 1
			else
				count[signup.s] = count[signup.s] + 1
			end
		end
	end
	return count
end

-- Members an officer put on the bench.
function Raids.Bench(raidID)
	local keys = {}
	for key, signup in pairs(Raids.Signups(raidID)) do
		if not signup.x and signup.s == "bench" then
			keys[#keys + 1] = key
		end
	end
	return keys
end

-- Drop raids that ended long ago; DKP history is kept separately and is not touched.
function Raids.Prune()
	local limit = GetServerTime() - KEEP
	for id, raid in pairs(ns.guild.raids) do
		if (raid.t or 0) < limit then
			ns.guild.raids[id] = nil
			ns.guild.signups[id] = nil
			ns.guild.reserves[id] = nil
		end
	end
	for id, record in pairs(ns.guild.attendance) do
		if (record.t or 0) < limit then
			ns.guild.attendance[id] = nil
		end
	end
end

-- Invite everyone signed up, converting to a raid group when the party is full.
local inviting
local function inviteMore()
	if not inviting then
		return
	end
	if GetTime() > inviting.deadline or #inviting.names == 0 then
		inviting = nil
		return
	end
	if not IsInRaid() then
		if GetNumGroupMembers() > 1 and inviting.total + GetNumGroupMembers() > 5 then
			C_PartyInfo.ConvertToRaid()
			return -- continues on GROUP_ROSTER_UPDATE
		elseif inviting.sent >= 4 then
			return -- party invites are out; continues once somebody joins
		end
	end
	local name = table.remove(inviting.names, 1)
	inviting.sent = inviting.sent + 1
	C_PartyInfo.InviteUnit(ns.TargetName(name))
	C_Timer.After(0.3, inviteMore)
end

function Raids.InviteAll(raidID)
	local inGroup = {}
	for _, key in ipairs((ns.Roster.InGroup())) do
		inGroup[key] = true
	end
	local names, offline = {}, 0
	for key, signup in pairs(Raids.Signups(raidID)) do
		if not signup.x and signup.s == "in" and not inGroup[key] and key ~= ns.playerGUID then
			local member = ns.Roster.byKey[key]
			if member and member.online then
				names[#names + 1] = member.name
			else
				offline = offline + 1
			end
		end
	end
	if #names == 0 then
		ns.Print(offline > 0 and "Nobody left to invite: %d signed-up players are offline." or "Everyone signed up is already here.", offline)
		return
	end
	ns.Print("Inviting %d players%s.", #names, offline > 0 and (", %d are offline"):format(offline) or "")
	inviting = { names = names, total = #names, sent = 0, deadline = GetTime() + 300 }
	inviteMore()
end

ns.RegisterEvent("GROUP_ROSTER_UPDATE", function()
	if inviting then
		C_Timer.After(0.5, inviteMore)
	end
end)

ns.On("GUILD_SELECTED", function()
	if ns.guild then
		Raids.Prune()
	end
end)

local SOON = 15 * 60
local reminded = {} -- raids whose start has already been mentioned

ns.On("ROSTER_READY", function()
	C_Timer.After(20, function()
		if not ns.guild or not ns.options.reminders then
			return
		end
		local raid = Raids.Current()
		local wait = raid and raid.t - GetServerTime()
		if wait and wait > 0 and wait < ns.DAY and not reminded[raid.id] then
			reminded[raid.id] = wait <= SOON
			local mine = Raids.MySignup(raid.id)
			ns.Print("%s starts %s. %s", raid.title, date("%A at %H:%M", raid.t),
				mine and "You're " .. Raids.STATUSES[mine.s]:lower() .. "." or "You haven't signed up yet: /guildwright raids")
		end
	end)
end)

-- A last call for everyone who said they'd come.
ns.RegisterEvent("PLAYER_LOGIN", function()
	C_Timer.NewTicker(30, function()
		if not ns.guild or not ns.Roster.ready or not ns.options.reminders then
			return
		end
		for _, raid in ipairs(Raids.List()) do
			local wait = raid.t - GetServerTime()
			local mine = wait > 0 and wait <= SOON and raid.state ~= "cancelled" and not reminded[raid.id] and Raids.MySignup(raid.id)
			if mine and mine.s ~= "out" then
				reminded[raid.id] = true
				local minutes = math.ceil(wait / 60)
				ns.Print("%s starts in %d %s. You're %s.", raid.title, minutes, minutes == 1 and "minute" or "minutes",
					mine.s == "in" and "signed up as " .. Raids.ROLES[mine.r]:lower() or Raids.STATUSES[mine.s]:lower())
			end
		end
	end)
end)
