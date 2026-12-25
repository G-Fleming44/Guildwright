-- Guild-wide settings (officers) and personal options.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color

local LEFT_W = 440

local function guildNumber(frame, key, label, y, high, low)
	local input = UI.Input(frame, 80, {
		numeric = true,
		max = 5,
		center = true,
		onDone = function(text)
			local value = ns.ToInt(text, low or 0, high)
			if value and value ~= ns.Setting(key) then
				ns.Comm.SaveSetting(key, value)
			end
			frame.inputs[key]:SetText(tostring(ns.Setting(key) or 0))
		end,
	})
	input:SetPoint("TOPLEFT", 20, y)
	local text = UI.Text(frame, "body", C.text, 300)
	text:SetPoint("LEFT", input, "RIGHT", 12, 0)
	text:SetText(label)
	frame.inputs[key] = input
	tinsert(frame.dkpOnly, input)
	tinsert(frame.dkpOnly, text)
end

local function option(parent, key, label, y, after)
	local check = UI.Check(parent, label, function()
		return ns.options[key]
	end, function(value)
		ns.options[key] = value
		if after then
			after()
		end
	end, 300)
	check:SetPoint("TOPLEFT", 20, y)
	return check
end

ns.AddPage({
	id = "settings",
	label = "Settings",
	title = "Settings",
	create = function(frame)
		local guild = UI.Panel(frame, LEFT_W, UI.PAGE_HEIGHT)
		guild:SetPoint("TOPLEFT")
		frame.guild = guild
		guild.inputs, guild.dkpOnly = {}, {}
		local heading = UI.Text(guild, "head", C.gold, LEFT_W - 40)
		heading:SetPoint("TOPLEFT", 20, -18)
		heading:SetText("For the whole guild")
		guild.who = UI.Text(guild, "small", C.dim, LEFT_W - 40)
		guild.who:SetPoint("TOPLEFT", 20, -36)

		guild.loot = UI.Segments(guild, { { "dkp", "DKP" }, { "sr", "Soft reserve" } }, 130, function()
			return ns.Setting("loot")
		end, function(value)
			if value ~= ns.Setting("loot") then
				ns.Comm.SaveSetting("loot", value)
			end
		end)
		guild.loot:SetPoint("TOPLEFT", 20, -82)
		UI.Label(guild, "Loot system", guild.loot)
		guild.lootNote = UI.Paragraph(guild, LEFT_W - 40)
		guild.lootNote:SetPoint("TOPLEFT", 20, -116)

		local points = UI.Text(guild, "small", C.dim, 300)
		points:SetPoint("TOPLEFT", 20, -162)
		points:SetText("Standard DKP amounts")
		tinsert(guild.dkpOnly, points)
		guildNumber(guild, "onTime", "for being on time", -180, 100000)
		guildNumber(guild, "boss", "for each boss killed", -212, 100000)
		guildNumber(guild, "finish", "for staying to the end", -244, 100000)
		guildNumber(guild, "decay", "% taken off by the Decay button", -276, 100)
		guildNumber(guild, "minBid", "lowest bid on an item", -308, 100000, 1)
		guildNumber(guild, "bidTime", "seconds to bid on an item", -340, 600, 10)

		guild.rank = UI.Dropdown(guild, 220, function()
			local options = {}
			for index = 1, GuildControlGetNumRanks() do
				local name = GuildControlGetRankName(index)
				options[index] = { index - 1, index == 1 and name .. " only" or name .. " and above" }
			end
			return options
		end, function()
			return ns.guild.perm.officer
		end, function(value)
			ns.Comm.SaveOfficerRank(value)
		end)
		guild.rank:SetPoint("TOPLEFT", 20, -340)
		guild.rankLabel = UI.Label(guild, "", guild.rank)

		local mine = UI.Panel(frame, UI.PAGE_WIDTH - LEFT_W - 12, UI.PAGE_HEIGHT)
		mine:SetPoint("TOPRIGHT")
		local title = UI.Text(mine, "head", C.gold, 300)
		title:SetPoint("TOPLEFT", 20, -18)
		title:SetText("Just for me")
		frame.options = {
			option(mine, "mondayFirst", "Start the week on Monday", -48),
			option(mine, "reminders", "Remind me of today's raid at login", -76),
			option(mine, "reserveTooltips", "Show who reserved an item in tooltips", -104),
			option(mine, "bossPrompt", "Offer to award DKP after boss kills", -132),
		}
		local note = UI.Paragraph(mine, 310)
		tinsert(guild.dkpOnly, frame.options[4])
		tinsert(guild.dkpOnly, note)
		note:SetPoint("TOPLEFT", 44, -156)
		note:SetText("Only appears when you lead the raid and the guild uses DKP.")

		-- Moves up when the DKP option above it is hidden.
		local syncBlock = CreateFrame("Frame", nil, mine)
		syncBlock:SetSize(320, 130)
		frame.syncBlock = syncBlock
		local sync = UI.Text(syncBlock, "head", C.gold, 300)
		sync:SetPoint("TOPLEFT")
		sync:SetText("Sync")
		frame.status = UI.Paragraph(syncBlock, 310, C.text, "body")
		frame.status:SetPoint("TOPLEFT", 0, -24)
		local button = UI.Button(syncBlock, "Sync now", 110, function()
			ns.Comm.SayHello(true)
			ns.RefreshPage()
		end)
		button:SetPoint("TOPLEFT", 0, -94)
	end,
	refresh = function(frame)
		local guild, officer = frame.guild, ns.IsOfficer()
		guild.who:SetText(officer and "Changes reach everyone who has the addon." or "Only officers can change these.")
		local dkp = ns.UsesDKP()
		for _, widget in ipairs(guild.dkpOnly) do
			widget:SetShown(dkp)
		end
		guild.rank:SetPoint("TOPLEFT", 20, dkp and -404 or -182)
		guild.rankLabel:SetText(dkp and "Who can manage raids and DKP (set by the guild master)" or "Who can manage raids (set by the guild master)")
		frame.syncBlock:SetPoint("TOPLEFT", 20, dkp and -206 or -156)
		guild.loot:Refresh()
		for _, button in ipairs(guild.loot.buttons) do
			button:SetActive(officer)
		end
		guild.lootNote:SetText(ns.UsesDKP() and "Raids show each player's DKP. Award points and charge for loot from the raid page."
			or "Raids show each player's soft reserves, imported from softres.it on the raid page. Item tooltips list who reserved them.")
		for key, input in pairs(guild.inputs) do
			if not input:HasFocus() then
				input:SetText(tostring(ns.Setting(key) or 0))
			end
			input:SetEnabled(officer)
			input:SetAlpha(officer and 1 or 0.5)
		end
		guild.rank:Refresh()
		guild.rank:SetActive(ns.IsGuildMaster())
		for _, check in ipairs(frame.options) do
			check:Refresh()
		end
		local waiting = ns.Comm.Pending()
		frame.status:SetText(waiting > 0 and ("Sending guild data, %d messages to go."):format(waiting)
			or ("Raids, sign-ups and %s sync by themselves while an officer with the addon is online."):format(dkp and "DKP" or "reserves"))
	end,
})
