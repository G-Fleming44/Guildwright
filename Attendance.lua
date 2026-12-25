-- Who was at each raid, and the boss award prompt.
--
-- An officer in the raid group records everyone they see once the raid has started; benched players count too.
-- Record: guild.attendance[raid id] = { t = raid start, p = { [member key] = revision } }
-- A negative revision means an officer marked them as absent. The larger revision wins, and what the addon
-- records by itself always uses the raid's start time, so several officers write exactly the same thing.
local _, ns = ...

local Attendance = {}
ns.Attendance = Attendance

Attendance.DAYS = 60
local NIGHT = 6 * 3600 -- raids starting within this time of each other are one raid night

local summary
local function invalidate()
	summary = nil
end

local function isRecent(record)
	return record.t > GetServerTime() - Attendance.DAYS * ns.DAY
end

local function counts(raidID)
	local raid = ns.guild.raids[raidID]
	return not raid or (raid.state ~= "deleted" and raid.state ~= "cancelled")
end

local function wasThere(record, key)
	return record ~= nil and (record.p[key] or 0) > 0
end

function Attendance.WasThere(raidID, key)
	return ns.guild ~= nil and wasThere(ns.guild.attendance[raidID], key)
end

-- The members recorded at a raid, or nil when nobody recorded it.
function Attendance.Present(raidID)
	local record = ns.guild and ns.guild.attendance[raidID]
	local keys = {}
	for key in pairs(record and record.p or {}) do
		if wasThere(record, key) then
			keys[#keys + 1] = key
		end
	end
	return #keys > 0 and keys or nil
end

local function summarise()
	local records = {}
	for id, record in pairs(ns.guild and ns.guild.attendance or {}) do
		if isRecent(record) and counts(id) and Attendance.Present(id) then
			records[#records + 1] = record
		end
	end
	table.sort(records, function(a, b)
		return a.t < b.t
	end)
	summary = { nights = 0, attended = {} }
	local start, seen
	for _, record in ipairs(records) do
		-- Two raids side by side are one night: nobody can be at both.
		if not start or record.t - start > NIGHT then
			start, seen = record.t, {}
			summary.nights = summary.nights + 1
		end
		for key in pairs(record.p) do
			if not seen[key] and wasThere(record, key) then
				seen[key] = true
				summary.attended[key] = (summary.attended[key] or 0) + 1
			end
		end
	end
end

-- Raid nights a member came to, and how many there were.
function Attendance.Get(key)
	if not summary then
		summarise()
	end
	return summary.attended[key] or 0, summary.nights
end

-- Calls fn(raid id, record) for every record guildmates should have.
function Attendance.Each(fn)
	for id, record in pairs(ns.guild.attendance) do
		if isRecent(record) and counts(id) then
			fn(id, record)
		end
	end
end

function Attendance.Merge(raidID, record)
	if type(raidID) ~= "string" or #raidID > 24 or not raidID:match("^%x+$") or type(record) ~= "table" or type(record.p) ~= "table" then
		return false
	end
	local limit = GetServerTime() + 3600
	local start = ns.ToInt(record.t, limit - 90 * ns.DAY, limit)
	if not start then
		return false
	end
	local mine = ns.guild.attendance[raidID] or { t = start, p = {} }
	local changed = false
	for key, revision in pairs(record.p) do
		revision = ns.ToInt(revision, -limit, limit)
		if type(key) == "string" and revision and math.abs(revision) > math.abs(mine.p[key] or 0) then
			mine.p[key] = revision
			changed = true
		end
	end
	if changed then
		ns.guild.attendance[raidID] = mine
		invalidate()
	end
	return changed
end

local function save(raid, revisions)
	local record = { t = raid.t, p = revisions }
	if Attendance.Merge(raid.id, record) then
		ns.Comm.Share({ attendance = { [raid.id] = record } })
		ns.Changed()
	end
end

-- An officer corrects the record.
function Attendance.Set(raidID, key, present)
	local raid = ns.Raids.Get(raidID)
	if not raid or raid.t > GetServerTime() or not ns.IsOfficer() then
		return
	end
	local record = ns.guild.attendance[raidID]
	local revision = math.max(GetServerTime(), math.abs(record and record.p[key] or 0) + 1)
	save(raid, { [key] = present and revision or -revision })
end

-- Everyone at this raid who isn't in the record yet.
local function unrecorded(raid)
	local record = ns.guild.attendance[raid.id]
	local found, any = {}, false
	local function add(key)
		if not (record and record.p[key]) then
			found[key] = raid.t
			any = true
		end
	end
	for _, key in ipairs((ns.Roster.InGroup())) do
		add(key)
	end
	for _, key in ipairs(ns.Raids.Bench(raid.id)) do
		add(key)
	end
	return any and found or nil
end

local waiting = false
local function record()
	local raid = ns.guild and ns.Roster.ready and ns.IsOfficer() and not waiting and ns.Raids.Running()
	if not raid or not unrecorded(raid) then
		return
	end
	-- With several officers in the raid, the random wait lets the first one's record reach the others.
	waiting = true
	C_Timer.After(math.random() * 10, function()
		waiting = false
		raid = ns.guild and ns.IsOfficer() and ns.Raids.Running()
		local found = raid and unrecorded(raid)
		if found then
			save(raid, found)
		end
	end)
end

ns.RegisterEvent("PLAYER_LOGIN", function()
	C_Timer.NewTicker(30, record)
end)

ns.On("GUILD_SELECTED", invalidate)
ns.On("CHANGED", invalidate)

-- ---------------------------------------------------------------- boss award

-- After a boss kill, offer the raid leader the boss award. Nothing is given without a click.
local function whenCalm(fn)
	if InCombatLockdown() or C_ChatInfo.InChatMessagingLockdown() then
		C_Timer.After(2, function()
			whenCalm(fn)
		end)
	else
		fn()
	end
end

ns.RegisterEvent("ENCOUNTER_END", function(_, encounterName, _, _, success)
	if ns.IsSecret(success) or success ~= 1 then
		return
	end
	local boss = not ns.IsSecret(encounterName) and ns.CleanText(encounterName, 60) or "Boss"
	if not ns.guild or not ns.options.bossPrompt or not ns.UsesDKP() or not IsInRaid() or not UnitIsGroupLeader("player") then
		return
	end
	if not ns.IsOfficer() or (ns.Setting("boss") or 0) <= 0 then
		return
	end
	C_Timer.After(3, function()
		whenCalm(function()
			ns.Dialogs.Award({ target = "group", amount = ns.Setting("boss"), reason = boss .. " killed" })
		end)
	end)
end)
