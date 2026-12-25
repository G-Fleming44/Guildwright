-- Each member's two main professions, so the guild can find an alchemist without asking.
-- Your own addon reads yours; nobody has to type anything in.
--
-- Record: guild.professions[member key] = { t = changed, p = { { i = skill line ID, n = name, r = rank } } }
local _, ns = ...

local Professions = {}
ns.Professions = Professions

local STEP = 25 -- share a higher rank every this many points, not after every craft

function Professions.Validate(record)
	if type(record) ~= "table" or type(record.p) ~= "table" then
		return nil
	end
	local time = ns.ToInt(record.t, 1, GetServerTime() + 3600)
	if not time then
		return nil
	end
	local clean = { t = time, p = {} }
	for index = 1, 2 do
		local profession = record.p[index]
		local id = type(profession) == "table" and ns.ToInt(profession.i, 1)
		if id then
			clean.p[#clean.p + 1] = { i = id, n = ns.CleanText(profession.n, 30), r = ns.ToInt(profession.r, 0, 1000) or 0 }
		end
	end
	return #clean.p > 0 and clean or nil
end

function Professions.Merge(key, record)
	record = Professions.Validate(record)
	if not record or type(key) ~= "string" then
		return false
	end
	local mine = ns.guild.professions[key]
	if mine and mine.t >= record.t then
		return false
	end
	ns.guild.professions[key] = record
	return true
end

-- "Alchemy 300, Herbalism 285", in the reader's own language where the game knows it. Empty when unknown.
function Professions.Text(key)
	local record = ns.guild and ns.guild.professions[key]
	local parts = {}
	for _, profession in ipairs(record and record.p or {}) do
		local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(profession.i)
		local name = info and info.professionName
		parts[#parts + 1] = ("%s %d"):format(name and name ~= "" and name or profession.n, profession.r)
	end
	return table.concat(parts, ", ")
end

local function read()
	local list = {}
	local first, second = GetProfessions()
	for _, index in ipairs({ first or false, second or false }) do
		if index then
			local name, _, rank, _, _, _, skillLine = GetProfessionInfo(index)
			if name and skillLine and not ns.IsSecret(name) and not ns.IsSecret(rank) and not ns.IsSecret(skillLine) then
				list[#list + 1] = { i = skillLine, n = name, r = rank }
			end
		end
	end
	return list
end

-- exact: also share a small rise in rank. Used once per login.
local function check(exact)
	local me = ns.guild and ns.Roster.Me()
	local list = me and read()
	if not list or #list == 0 then
		return -- not loaded yet, or none learned
	end
	local old = ns.guild.professions[me.key]
	local changed = not old or #old.p ~= #list
	for index, profession in ipairs(list) do
		local before = old and old.p[index]
		if not before or before.i ~= profession.i or math.abs(profession.r - before.r) >= (exact and 1 or STEP) then
			changed = true
		end
	end
	if not changed then
		return
	end
	local record = { t = math.max(GetServerTime(), (old and old.t or 0) + 1), p = list }
	if Professions.Merge(me.key, record) then
		ns.Comm.Share({ professions = { [me.key] = ns.guild.professions[me.key] } })
		ns.Changed()
	end
end

ns.On("ROSTER_READY", function()
	C_Timer.After(5 + math.random() * 15, function()
		check(true)
	end)
end)

ns.RegisterEvent("SKILL_LINES_CHANGED", function()
	ns.Debounce("professions", 30, check)
end)
