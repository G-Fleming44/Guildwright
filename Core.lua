-- Namespace, saved data, events and small helpers shared by every file.
local ADDON, ns = ...

ns.VERSION = "1.5.0"
ns.DAY = 86400
ns.WEEK = 604800

-- ---------------------------------------------------------------- helpers

function ns.Print(text, ...)
	if select("#", ...) > 0 then
		text = text:format(...)
	end
	print("|cffd9b45bGonfalon:|r " .. text)
end

-- Values read during restricted content can be "secret": they may be shown but never compared.
function ns.IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) or false
end

-- Text typed by other players is shown in our window, so strip colour, texture and link codes.
function ns.CleanText(value, maxLength)
	if type(value) ~= "string" then
		return ""
	end
	value = value:gsub("|", ""):gsub("[%c]", " ")
	return strtrim(value:sub(1, maxLength or 200))
end

function ns.ToInt(value, low, high)
	value = tonumber(value)
	if not value or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	value = value >= 0 and math.floor(value + 0.5) or -math.floor(-value + 0.5)
	if (low and value < low) or (high and value > high) then
		return nil
	end
	return value
end

-- Forever characters have a surname instead of a realm. The client may spell the same
-- character "Cline Gloomhaunt" or "Cline-Gloomhaunt"; the addon always stores the first form.
function ns.CleanName(raw)
	if type(raw) ~= "string" or ns.IsSecret(raw) then
		return nil
	end
	local name = strtrim(raw)
	local realm = (GetRealmName() or ""):gsub("[%s%-]", "")
	if realm ~= "" then
		local before, after = name:match("^(.+)%-(.-)$")
		if before and after:gsub("%s", ""):lower() == realm:lower() then
			name = before
		end
	end
	name = name:gsub("%-", " "):gsub("%s+", " ")
	name = strtrim(name)
	return name ~= "" and name or nil
end

-- Whispers and invites take the hyphenated spelling.
function ns.TargetName(name)
	return (name:gsub(" ", "-"))
end

function ns.FirstName(name)
	return name:match("^(%S+)") or name
end

function ns.UnitName(unit)
	local first, last = UnitNameUnmodified(unit)
	if ns.IsSecret(first) or ns.IsSecret(last) or not first then
		return nil
	end
	if last and last ~= "" then
		return ns.CleanName(first .. " " .. last)
	end
	return ns.CleanName(first)
end

function ns.NewID()
	return ("%x%05x"):format(GetServerTime(), math.random(0, 0xfffff))
end

function ns.Hash(text)
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + text:byte(i)) % 2147483647
	end
	return h
end

function ns.ClassColor(classFile)
	local color = classFile and RAID_CLASS_COLORS[classFile]
	if color then
		return color.r, color.g, color.b
	end
	return 0.75, 0.75, 0.75
end

function ns.Ago(timestamp)
	local seconds = math.max(0, GetServerTime() - (timestamp or 0))
	if seconds < 90 then
		return "just now"
	elseif seconds < 5400 then
		return ("%d min ago"):format(math.floor(seconds / 60 + 0.5))
	elseif seconds < 2 * ns.DAY then
		return ("%d h ago"):format(math.floor(seconds / 3600 + 0.5))
	end
	return ("%d days ago"):format(math.floor(seconds / ns.DAY))
end

-- Run fn once shortly after the last of a burst of calls.
local pending = {}
function ns.Debounce(key, delay, fn)
	if pending[key] then
		return
	end
	pending[key] = true
	C_Timer.After(delay, function()
		pending[key] = nil
		fn()
	end)
end

-- ---------------------------------------------------------------- internal messages

local listeners = {}

function ns.On(message, fn)
	listeners[message] = listeners[message] or {}
	table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
	for _, fn in ipairs(listeners[message] or {}) do
		fn(...)
	end
end

-- Every data change ends up here; the window redraws at most a few times per second.
function ns.Changed()
	ns.Debounce("changed", 0.1, function()
		ns.Fire("CHANGED")
	end)
end

-- ---------------------------------------------------------------- game events

local frame = CreateFrame("Frame")
local handlers = {}

function ns.RegisterEvent(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		fn(...)
	end
end)

-- ---------------------------------------------------------------- saved data

local DEFAULT_OPTIONS = {
	mondayFirst = true,
	reminders = true,
	bossPrompt = true,
	reserveTooltips = true,
}

ns.DEFAULT_SETTINGS = {
	loot = "dkp", -- "dkp" or "sr"
	onTime = 10,
	boss = 10,
	finish = 10,
	decay = 10,
	minBid = 10,
	bidTime = 45,
	bankTabs = {},
}

local function newGuild()
	return {
		perm = { rev = 0, officer = 1 },
		settings = { rev = 0 },
		ledger = {},
		raids = {},
		signups = {},
		reserves = {},
		attendance = {},
		loot = {},
		professions = {},
		names = {},
		bank = nil,
	}
end

function ns.Setting(key)
	local value = ns.guild and ns.guild.settings[key]
	if value == nil then
		value = ns.DEFAULT_SETTINGS[key]
	end
	return value
end

function ns.UsesDKP()
	return ns.Setting("loot") ~= "sr"
end

-- Point ns.guild at the saved data of the guild this character is in (nil without a guild).
function ns.SelectGuild()
	local name = IsInGuild() and GetGuildInfo("player") or nil
	if ns.IsSecret(name) then
		return
	end
	if not name and IsInGuild() then
		return -- the name isn't loaded yet; the roster update calls this again
	end
	if name == ns.guildName then
		return
	end
	ns.guildName = name
	if name then
		local guild = GonfalonDB.guilds[name]
		if type(guild) ~= "table" then
			guild = {}
			GonfalonDB.guilds[name] = guild
		end
		for key, value in pairs(newGuild()) do
			if type(guild[key]) ~= "table" then
				guild[key] = value
			end
		end
		ns.guild = guild
	else
		ns.guild = nil
	end
	ns.Fire("GUILD_SELECTED")
	ns.Changed()
end

local function copyTable(source)
	local copy = {}
	for key, value in pairs(source) do
		copy[key] = type(value) == "table" and copyTable(value) or value
	end
	return copy
end

-- The addon was called Guildwright before 1.5.0 and Guild Steward before 1.2.0. Other addons use those
-- names too, so old data is only taken over when it holds this addon's DKP ledger and sign-ups.
local function isOurs(db)
	if type(db) == "table" and type(db.guilds) == "table" then
		for _, guild in pairs(db.guilds) do
			if type(guild) == "table" and type(guild.ledger) == "table" and type(guild.signups) == "table" then
				return true
			end
		end
	end
	return false
end

ns.RegisterEvent("ADDON_LOADED", function(name)
	if name ~= ADDON then
		return
	end
	if type(GonfalonDB) ~= "table" then
		-- The game keeps saved data per addon folder, so the old data is only visible while the old
		-- folder is still installed.
		GonfalonDB = {}
		for _, folder in ipairs({ "Guildwright", "GuildSteward" }) do
			local old = _G[folder .. "DB"]
			if isOurs(old) then
				GonfalonDB = copyTable(old)
				ns.movedFrom = folder
				break
			end
		end
	end
	local db = GonfalonDB
	db.version = 1
	db.guilds = type(db.guilds) == "table" and db.guilds or {}
	db.options = type(db.options) == "table" and db.options or {}
	for key, value in pairs(DEFAULT_OPTIONS) do
		if db.options[key] == nil then
			db.options[key] = value
		end
	end
	ns.options = db.options
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
	ns.playerName = ns.UnitName("player") or "?"
	ns.playerGUID = UnitGUID("player")
	ns.playerClass = select(2, UnitClass("player"))
	ns.SelectGuild()
	if IsInGuild() then
		C_GuildInfo.GuildRoster()
	end
	if ns.movedFrom then
		ns.Print("Your data from the old %s folder has been copied over. Log out once to save it, then delete that folder.", ns.movedFrom)
	end
end)

ns.RegisterEvent("PLAYER_GUILD_UPDATE", function()
	ns.SelectGuild()
	if IsInGuild() then
		C_GuildInfo.GuildRoster()
	end
end)

-- ---------------------------------------------------------------- slash command

SLASH_GONFALON1 = "/gonfalon"
SLASH_GONFALON2 = "/gon"
SlashCmdList.GONFALON = function(text)
	local typed = strtrim(text or "")
	text = typed:lower()
	if text == "sync" then
		ns.Comm.SayHello(true)
		ns.Print("Asking online officers for the latest guild data.")
	elseif ns.UsesDKP() and text:match("^bid%f[%A]") then
		ns.OpenBidding(typed:match("|c.-|h|r") or typed:match("|H.-|h.-|h"))
	elseif text == "minimap" then
		ns.ToggleMinimapButton()
	elseif text == "" then
		ns.ToggleWindow()
	elseif not ns.OpenPage(text) then
		ns.Print("Commands: /gonfalon, /gonfalon calendar, raids, members,%s bank, settings, minimap, sync", ns.UsesDKP() and " dkp, bid," or " loot,")
	end
end

function Gonfalon_OnCompartmentClick()
	ns.ToggleWindow()
end
