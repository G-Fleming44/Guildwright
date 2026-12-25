-- The guild member list and who counts as an officer.
local _, ns = ...

local Roster = { list = {}, byKey = {}, byName = {}, byFirst = {}, ready = false }
ns.Roster = Roster

-- Members are keyed by GUID so a rename never loses DKP. The lower-case name is only
-- used when the client gives no GUID.
local function memberKey(guid, name)
	if type(guid) == "string" and not ns.IsSecret(guid) and guid ~= "" then
		return guid
	end
	return name:lower()
end

function Roster.Rebuild()
	ns.SelectGuild()
	if not ns.guild then
		Roster.list, Roster.byKey, Roster.byName, Roster.byFirst = {}, {}, {}, {}
		Roster.ready = false
		return
	end
	local total = GetNumGuildMembers()
	if ns.IsSecret(total) or not total or total == 0 then
		return
	end
	local list, byKey, byName, byFirst = {}, {}, {}, {}
	for index = 1, total do
		local rawName, rank, rankIndex, level, _, zone, note, officerNote, online, _, classFile, _, _, _, _, _, guid =
			GetGuildRosterInfo(index)
		if ns.IsSecret(rawName) or ns.IsSecret(online) then
			return -- restricted content: keep the last good list
		end
		local name = ns.CleanName(rawName)
		if name then
			local years, months, days, hours = GetGuildRosterLastOnline(index)
			local member = {
				key = memberKey(guid, name),
				guid = guid,
				name = name,
				rank = rank or "",
				rankIndex = rankIndex or 99,
				level = level or 0,
				zone = zone or "",
				note = note or "",
				officerNote = officerNote or "",
				online = online and true or false,
				class = classFile,
				offlineHours = (((years or 0) * 12 + (months or 0)) * 30.5 + (days or 0)) * 24 + (hours or 0),
			}
			list[#list + 1] = member
			byKey[member.key] = member
			byName[name:lower()] = member
			local first = ns.FirstName(name):lower()
			byFirst[first] = byFirst[first] == nil and member or false -- false: more than one
			ns.guild.names[member.key] = { n = name, c = classFile }
		end
	end
	if #list == 0 then
		return
	end
	-- With "show offline members" unticked the client can hold back the offline half.
	if #list < total and not GetGuildRosterShowOffline() and not Roster.askedOffline then
		Roster.askedOffline = true
		SetGuildRosterShowOffline(true)
		C_GuildInfo.GuildRoster()
	end
	Roster.list, Roster.byKey, Roster.byName, Roster.byFirst = list, byKey, byName, byFirst
	local first = not Roster.ready
	Roster.ready = true
	if first then
		ns.Fire("ROSTER_READY")
	end
	ns.Changed()
end

-- Find a member by full name, or by first name when only one member has it.
function Roster.Find(name)
	name = ns.CleanName(name)
	if not name then
		return nil
	end
	local lower = name:lower()
	return Roster.byName[lower] or (not lower:find(" ") and Roster.byFirst[lower]) or nil
end

function Roster.Name(key)
	local member = Roster.byKey[key]
	if member then
		return member.name, member.class
	end
	local cached = ns.guild and ns.guild.names[key]
	if cached then
		return cached.n, cached.c
	end
	return "Former member", nil
end

function Roster.Me()
	return Roster.byKey[ns.playerGUID or ""] or Roster.byName[(ns.playerName or ""):lower()]
end

function Roster.IsOfficerRank(rankIndex)
	return rankIndex ~= nil and ns.guild ~= nil and rankIndex <= (ns.guild.perm.officer or 1)
end

function ns.IsGuildMaster()
	return IsInGuild() and IsGuildLeader() or false
end

function ns.IsOfficer()
	if not ns.guild then
		return false
	end
	if ns.IsGuildMaster() then
		return true
	end
	local me = Roster.Me()
	return me ~= nil and Roster.IsOfficerRank(me.rankIndex)
end

local function groupUnits()
	local prefix = IsInRaid() and "raid" or "party"
	local units = { "player" }
	for index = 1, GetNumGroupMembers() do
		units[#units + 1] = prefix .. index
	end
	return units
end

-- The guild member behind a name in the group's chat. Outsiders can share a member's first name,
-- so this matches players who are really in the group and then checks that player's identity.
function Roster.FindInGroup(name)
	name = ns.CleanName(name)
	if not name then
		return nil
	end
	local lower = name:lower()
	local match, several
	for _, unit in ipairs(groupUnits()) do
		local unitName = UnitExists(unit) and ns.UnitName(unit)
		local guid = unitName and UnitGUID(unit)
		if unitName and guid and not ns.IsSecret(guid) then
			if unitName:lower() == lower then
				return Roster.byKey[guid] or Roster.byKey[lower]
			elseif not lower:find(" ") and ns.FirstName(unitName):lower() == lower and guid ~= match then
				several = match ~= nil
				match = guid
			end
		end
	end
	return match and not several and Roster.byKey[match] or nil
end

-- Guild members in the current party or raid.
function Roster.InGroup()
	local found, strangers = {}, 0
	local seen = {}
	for _, unit in ipairs(groupUnits()) do
		if UnitExists(unit) and UnitIsPlayer(unit) then
			local guid = UnitGUID(unit)
			local member
			if guid and not ns.IsSecret(guid) then
				member = Roster.byKey[guid]
			end
			if not member then
				local name = ns.UnitName(unit)
				member = name and Roster.byName[name:lower()]
			end
			if member then
				if not seen[member.key] then
					seen[member.key] = true
					found[#found + 1] = member.key
				end
			else
				strangers = strangers + 1
			end
		end
	end
	return found, strangers
end

ns.On("GUILD_SELECTED", function()
	Roster.ready = false
end)

ns.RegisterEvent("GUILD_ROSTER_UPDATE", function()
	ns.Debounce("roster", 0.5, Roster.Rebuild)
end)
